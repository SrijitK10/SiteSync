import { Injectable, Logger, NotFoundException, BadRequestException, ForbiddenException } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { Model } from 'mongoose';
import { ConfigService } from '@nestjs/config';
import { randomUUID } from 'crypto';
import { AssistantMessage, AssistantMessageDocument, AssistantIntent, AssistantExecutionStatus } from './entities/assistant-message.entity';
import { Project, ProjectDocument } from '../projects/entities/project.entity';
import { Flat, FlatDocument } from '../flats/entities/flat.entity';
import { Contractor, ContractorDocument } from '../contractors/entities/contractor.entity';
import { TasksService } from '../tasks/tasks.service';
import { AttendanceService } from '../attendance/attendance.service';
import { MilestonesService } from '../milestones/milestones.service';
import { MaterialsService } from '../materials/materials.service';
import { buildIdFilter, toCleanObject, toCleanObjects } from '../common/mongo-id.util';

@Injectable()
export class AssistantService {
  private readonly logger = new Logger(AssistantService.name);

  constructor(
    @InjectModel(AssistantMessage.name)
    private messageRepository: Model<AssistantMessageDocument>,
    @InjectModel(Project.name)
    private projectRepository: Model<ProjectDocument>,
    @InjectModel(Flat.name)
    private flatRepository: Model<FlatDocument>,
    @InjectModel(Contractor.name)
    private contractorRepository: Model<ContractorDocument>,
    private readonly tasksService: TasksService,
    private readonly attendanceService: AttendanceService,
    private readonly milestonesService: MilestonesService,
    private readonly materialsService: MaterialsService,
    private readonly configService: ConfigService,
  ) {}

  private getGeminiApiKey(): string | null {
    return (
      process.env.GEMINI_API_KEY ||
      this.configService.get<string>('GEMINI_API_KEY') ||
      null
    );
  }

  /**
   * Main entrypoint: Takes plain text from user, extracts intent & entities,
   * creates an AssistantMessage in DB, and returns it to the client.
   */
  async processUserMessage(rawText: string, user: { id: string; name?: string; role?: string }): Promise<AssistantMessage> {
    if (!rawText || !rawText.trim()) {
      throw new BadRequestException('Message text cannot be empty');
    }

    const trimmedInput = rawText.trim();

    // 1. Fetch available project, flat, contractor, and material catalog data for accurate entity mapping
    const [projects, flats, contractors, catalogs] = await Promise.all([
      this.projectRepository.find().select('id name location').lean().exec(),
      this.flatRepository.find().select('id flat_number project_id').lean().exec(),
      this.contractorRepository.find().select('id name').lean().exec(),
      this.materialsService.findAllCatalog().catch(() => []),
    ]);

    const cleanProjects = toCleanObjects<any>(projects);
    const cleanFlats = toCleanObjects<any>(flats);
    const cleanContractors = toCleanObjects<any>(contractors);
    const cleanCatalogs = toCleanObjects<any>(catalogs);

    // 2. Parse input using Gemini LLM (or regex fallback if API key not provided)
    let parsedResult = await this.parseWithGemini(trimmedInput, cleanProjects, cleanFlats, cleanContractors, cleanCatalogs);

    if (!parsedResult) {
      parsedResult = this.heuristicFallbackParse(trimmedInput, cleanProjects, cleanFlats, cleanContractors, cleanCatalogs);
    }

    // 3. Format a friendly response
    const reply = this.generateFriendlyReply(parsedResult);

    // 4. Save to assistant_messages collection
    const assistantMessage = new this.messageRepository({
      user_id: user.id,
      user_name: user.name || 'Site User',
      user_role: user.role || 'site_manager',
      raw_input: trimmedInput,
      intent: parsedResult.intent || AssistantIntent.UNKNOWN,
      parsed_data: parsedResult,
      execution_status: AssistantExecutionStatus.PENDING,
      created_record_id: null,
      assistant_reply: reply,
    });

    const saved = await assistantMessage.save();
    return toCleanObject<AssistantMessage>(saved);
  }

  /**
   * Multimodal Voice entrypoint: Takes recorded audio (.m4a/.aac/.wav), sends to Gemini
   * Multimodal Audio API, extracts multi-actions and returns AssistantMessage.
   */
  async processUserAudio(
    audioBuffer: Buffer,
    mimeType: string,
    user: { id: string; name?: string; role?: string },
  ): Promise<AssistantMessage> {
    if (!audioBuffer || audioBuffer.length === 0) {
      throw new BadRequestException('Audio file cannot be empty');
    }

    const [projects, flats, contractors, catalogs] = await Promise.all([
      this.projectRepository.find().select('id name location').lean().exec(),
      this.flatRepository.find().select('id flat_number project_id').lean().exec(),
      this.contractorRepository.find().select('id name').lean().exec(),
      this.materialsService.findAllCatalog().catch(() => []),
    ]);

    const cleanProjects = toCleanObjects<any>(projects);
    const cleanFlats = toCleanObjects<any>(flats);
    const cleanContractors = toCleanObjects<any>(contractors);
    const cleanCatalogs = toCleanObjects<any>(catalogs);

    let parsedResult = await this.parseWithGeminiAudio(
      audioBuffer,
      mimeType,
      cleanProjects,
      cleanFlats,
      cleanContractors,
      cleanCatalogs,
    );

    const rawInput = parsedResult?.transcription || '[Voice Recording]';

    if (!parsedResult) {
      parsedResult = {
        intent: AssistantIntent.UNKNOWN,
        actions: [],
        error: 'Audio could not be understood clearly. Please try again.',
      };
    }

    const reply = this.generateFriendlyReply(parsedResult);

    const assistantMessage = new this.messageRepository({
      user_id: user.id,
      user_name: user.name || 'Site User',
      user_role: user.role || 'site_manager',
      raw_input: rawInput,
      intent: parsedResult.intent || AssistantIntent.UNKNOWN,
      parsed_data: parsedResult,
      execution_status: AssistantExecutionStatus.PENDING,
      created_record_id: null,
      assistant_reply: reply,
    });

    const saved = await assistantMessage.save();
    return toCleanObject<AssistantMessage>(saved);
  }

  /**
   * Builds the comprehensive civil engineering context and rules prompt
   */
  private buildSystemPrompt(projects: any[], flats: any[], contractors: any[], catalogs: any[]): string {
    const projectContext = projects.map(p => ({ id: p.id, name: p.name, location: p.location }));
    const flatContext = flats.map(f => ({ id: f.id, flat_number: f.flat_number, project_id: f.project_id }));
    const contractorContext = contractors.map(c => ({ id: c.id, name: c.name }));
    const catalogContext = catalogs.map(c => ({ id: c.id, sku: c.sku, name: c.name, category: c.category, unit: c.unit }));

    return `You are the intelligent civil construction site assistant for SiteSync.
Your task is to understand messages spoken or written by site managers and workers in Bengali script (বাংলা), Romanized Bengali ("Banglish", e.g. "rupayan aster harkash 4 labour 5 mistri 50 bosta cement laglo"), Hindi (हिन्दी), or English.
You can extract SINGLE OR MULTIPLE ACTIONS from one turn into:
1. "attendance": worker counts (labour, mistri, santras, maati kata) and contractor name.
2. "task": tasks ongoing, pending, or completed in a project/flat.
3. "material_consumed": daily consumption of materials on-site (e.g. "50 bosta cement laglo", "putty 20kg used").
4. "material_request": requisition of needed materials (e.g. "kal 100 bosta cement lagbe urgent", "need river sand 2 trucks").

Available Projects:
${JSON.stringify(projectContext)}

Available Flats:
${JSON.stringify(flatContext)}

Available Contractors:
${JSON.stringify(contractorContext)}

Available Material SKUs:
${JSON.stringify(catalogContext)}

Vocabulary & Construction Terms in West Bengal / Bangladesh / India:
- "labour" / "lebar" / "lebor" / "লেবার" -> labour count
- "mistri" / "rajmistri" / "মিস্ত্রি" -> mason / mistri count
- "maati kata" / "mati kata" / "মাটি কাটা" -> earth excavation / digging workers count
- "santras" / "shantrash" / "shuttering" / "সান্ত্রাস" -> shuttering workers count
- "bosta" / "বস্তা" / "bag" / "bags" -> cement / putty bags
- "tmt" / "sariya" / "rod" / "রড" -> steel rebar
- "balu" / "sand" / "বালি" -> river sand
- "pathor" / "stone chips" / "পাথর" -> aggregate / stone chips
- "it" / "brick" / "ইট" -> bricks
- Task terms: "pending", "baaki", "baki ache", "shesh", "complete", "dhalai", "putty", "plaster", "cement", "tiles", "wiring", "plumbing", "gathuni" / "brickwork".
- Consumption terms: "laglo", "used", "spent", "khoroch holo", "legeche".
- Requisition terms: "lagbe", "need", "order", "pathao", "chai", "urgent".

Classification Rules:
1. If MULTIPLE actions are present (e.g., attendance AND material consumed AND/OR task update), set "intent": "multi_action", and populate EVERY action inside the "actions" array.
2. If only ONE action is present, set "intent" to that type ("attendance" | "task" | "material_consumed" | "material_request") and also include that 1 action in "actions".
3. Fuzzy-match project names to the closest in Available Projects and provide its exact project_id.
4. Match flat numbers to flat_id where appropriate.
5. Fuzzy-match materials to closest SKU in Available Material SKUs and provide its material_sku_id, standard item_name, quantity, and unit.
6. Provide an accurate "transcription" of user speech in Romanized English/Bengali or natural text.

Respond with ONLY valid JSON strictly adhering to this schema:
{
  "intent": "multi_action" | "attendance" | "task" | "material_consumed" | "material_request" | "unknown",
  "transcription": string | null,
  "project_id": string | null,
  "project_name": string | null,
  "flat_id": string | null,
  "flat_number": string | null,
  "contractor_name": string | null,
  "labourers_count": number,
  "mistris_count": number,
  "maati_kata_count": number,
  "santras_count": number,
  "work_description": string | null,
  "title": string | null,
  "description": string | null,
  "status": "todo" | "in_progress" | "completed",
  "material_sku_id": string | null,
  "item_name": string | null,
  "quantity": number,
  "unit": string | null,
  "urgency": "low" | "medium" | "high" | "urgent",
  "notes": string | null,
  "actions": [
    {
      "type": "attendance" | "task" | "material_consumed" | "material_request",
      "project_id": string | null,
      "project_name": string | null,
      "flat_id": string | null,
      "flat_number": string | null,
      "contractor_name": string | null,
      "labourers_count": number,
      "mistris_count": number,
      "maati_kata_count": number,
      "santras_count": number,
      "work_description": string | null,
      "title": string | null,
      "description": string | null,
      "status": "todo" | "in_progress" | "completed",
      "material_sku_id": string | null,
      "item_name": string | null,
      "quantity": number,
      "unit": string | null,
      "urgency": "low" | "medium" | "high" | "urgent",
      "notes": string | null,
      "summary": string
    }
  ]
}`;
  }

  /**
   * LLM Extraction via Google Gemini Flash
   */
  private async parseWithGemini(
    text: string,
    projects: any[],
    flats: any[],
    contractors: any[],
    catalogs: any[],
  ): Promise<any | null> {
    const apiKey = this.getGeminiApiKey();
    if (!apiKey) {
      this.logger.warn('GEMINI_API_KEY is not configured. Falling back to heuristic parser.');
      return null;
    }

    const systemPrompt = this.buildSystemPrompt(projects, flats, contractors, catalogs);
    const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${apiKey}`;

    try {
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              role: 'user',
              parts: [
                { text: systemPrompt },
                { text: `User Message: "${text}"` },
              ],
            },
          ],
          generationConfig: {
            temperature: 0.1,
            responseMimeType: 'application/json',
          },
        }),
      });

      if (!response.ok) {
        this.logger.warn(`Gemini 2.0-flash returned ${response.status}, trying gemini-1.5-flash...`);
        return await this.fallbackGemini15(text, systemPrompt, apiKey);
      }

      const data = await response.json();
      const content = data?.candidates?.[0]?.content?.parts?.[0]?.text;
      if (!content) return null;

      const parsed = JSON.parse(content);
      if (!parsed.transcription) parsed.transcription = text;
      return parsed;
    } catch (e) {
      this.logger.error('Gemini call failed', e);
      return null;
    }
  }

  /**
   * Multimodal Audio Parsing via Google Gemini Flash
   */
  private async parseWithGeminiAudio(
    audioBuffer: Buffer,
    mimeType: string,
    projects: any[],
    flats: any[],
    contractors: any[],
    catalogs: any[],
  ): Promise<any | null> {
    const apiKey = this.getGeminiApiKey();
    if (!apiKey) {
      this.logger.warn('GEMINI_API_KEY is not configured for audio parsing.');
      return null;
    }

    const systemPrompt = this.buildSystemPrompt(projects, flats, contractors, catalogs);
    const base64Audio = audioBuffer.toString('base64');
    const effectiveMimeType = mimeType || 'audio/m4a';

    const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${apiKey}`;

    try {
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              role: 'user',
              parts: [
                { text: systemPrompt + '\nListen carefully to the audio, transcribe accurately, and extract all construction actions.' },
                {
                  inlineData: {
                    mimeType: effectiveMimeType,
                    data: base64Audio,
                  },
                },
              ],
            },
          ],
          generationConfig: {
            temperature: 0.1,
            responseMimeType: 'application/json',
          },
        }),
      });

      if (!response.ok) {
        this.logger.warn(`Gemini 2.0-flash audio returned ${response.status}, trying gemini-1.5-flash...`);
        return await this.fallbackGeminiAudio15(audioBuffer, effectiveMimeType, systemPrompt, apiKey);
      }

      const data = await response.json();
      const content = data?.candidates?.[0]?.content?.parts?.[0]?.text;
      if (!content) return null;

      return JSON.parse(content);
    } catch (e) {
      this.logger.error('Gemini audio call failed', e);
      return null;
    }
  }

  private async fallbackGeminiAudio15(
    audioBuffer: Buffer,
    mimeType: string,
    systemPrompt: string,
    apiKey: string,
  ): Promise<any | null> {
    const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=${apiKey}`;
    try {
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              role: 'user',
              parts: [
                { text: systemPrompt + '\nListen carefully to the audio, transcribe accurately, and extract all construction actions.' },
                {
                  inlineData: {
                    mimeType,
                    data: audioBuffer.toString('base64'),
                  },
                },
              ],
            },
          ],
          generationConfig: {
            temperature: 0.1,
            responseMimeType: 'application/json',
          },
        }),
      });
      if (!response.ok) return null;
      const data = await response.json();
      const content = data?.candidates?.[0]?.content?.parts?.[0]?.text;
      return content ? JSON.parse(content) : null;
    } catch (err) {
      this.logger.error('Gemini 1.5 audio fallback failed', err);
      return null;
    }
  }

  private async fallbackGemini15(text: string, systemPrompt: string, apiKey: string): Promise<any | null> {
    const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-1.5-flash:generateContent?key=${apiKey}`;
    try {
      const response = await fetch(url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          contents: [
            {
              role: 'user',
              parts: [
                { text: systemPrompt },
                { text: `User Message: "${text}"` },
              ],
            },
          ],
          generationConfig: {
            temperature: 0.1,
            responseMimeType: 'application/json',
          },
        }),
      });
      if (!response.ok) return null;
      const data = await response.json();
      const content = data?.candidates?.[0]?.content?.parts?.[0]?.text;
      return content ? JSON.parse(content) : null;
    } catch (err) {
      this.logger.error('Gemini 1.5 fallback also failed', err);
      return null;
    }
  }

  /**
   * Resilient heuristic parser when AI API key is not present or offline
   */
  private heuristicFallbackParse(text: string, projects: any[], flats: any[], contractors: any[], catalogs: any[] = []): any {
    const lower = text.toLowerCase();
    const actions: any[] = [];

    // 1. Match project
    let matchedProject = projects.find(p => lower.includes(p.name.toLowerCase()));
    if (!matchedProject) {
      matchedProject = projects.find(p => {
        const words = (p.name || '').toLowerCase().split(/\s+/);
        return words.some((w: string) => w.length > 3 && lower.includes(w));
      });
    }

    const projectId = matchedProject ? matchedProject.id : (projects[0]?.id || null);
    const projectName = matchedProject ? matchedProject.name : (projects[0]?.name || null);

    // 2. Match flat
    const flatNumMatch = text.match(/\b(\d{3,4}|[A-Za-z]-?\d{1,3})\b/);
    let matchedFlat = null;
    if (flatNumMatch) {
      const flatNumStr = flatNumMatch[1];
      matchedFlat = flats.find(f => f.flat_number.toLowerCase() === flatNumStr.toLowerCase() && (!projectId || f.project_id === projectId));
    }

    // 3. Check for Attendance
    const isAttendance =
      lower.includes('labour') ||
      lower.includes('lebar') ||
      lower.includes('mistri') ||
      lower.includes('santras') ||
      lower.includes('mati kata') ||
      lower.includes('attendance');

    if (isAttendance) {
      const labourMatch = lower.match(/(\d+)\s*(?:labour|lebar|lebor|জন লেবার)/i);
      const mistriMatch = lower.match(/(\d+)\s*(?:mistri|rajmistri|জন মিস্ত্রি)/i);
      const santrasMatch = lower.match(/(\d+)\s*(?:santras|shantrash)/i);
      const matiKataMatch = lower.match(/(\d+)\s*(?:mati\s*kata|maati\s*kata)/i);

      let contractorName = null;
      for (const c of contractors) {
        if (lower.includes(c.name.toLowerCase())) {
          contractorName = c.name;
          break;
        }
      }

      if (!contractorName) {
        const tokens = text.split(/\s+/);
        const nonKeywords = tokens.filter(t => {
          const lt = t.toLowerCase();
          return !['rupayan', 'aster', 'dahlia', 'labour', 'lebar', 'mistri', 'santras', 'cement', 'used', 'need'].includes(lt) && !/\d+/.test(lt);
        });
        if (nonKeywords.length > 0) contractorName = nonKeywords[0];
      }

      actions.push({
        type: 'attendance',
        project_id: projectId,
        project_name: projectName,
        contractor_name: contractorName || 'General Contractor',
        labourers_count: labourMatch ? parseInt(labourMatch[1], 10) : 0,
        mistris_count: mistriMatch ? parseInt(mistriMatch[1], 10) : 0,
        maati_kata_count: matiKataMatch ? parseInt(matiKataMatch[1], 10) : 0,
        santras_count: santrasMatch ? parseInt(santrasMatch[1], 10) : 0,
        work_description: text,
        summary: `Attendance: ${labourMatch ? labourMatch[1] : 0} Labour, ${mistriMatch ? mistriMatch[1] : 0} Mistri`,
      });
    }

    // 4. Check for Material Consumption (- Used)
    const isConsumed = lower.includes('laglo') || lower.includes('legeche') || lower.includes('used') || lower.includes('khoroch');
    if (isConsumed) {
      const qtyMatch = lower.match(/(\d+)\s*(?:bosta|bag|bags|kg|ton|units|বস্তা)?\s*(?:cement|putty|sand|balu|steel)/i) ||
                       lower.match(/(?:cement|putty|sand|balu|steel)\s*(\d+)/i);
      const qty = qtyMatch ? parseInt(qtyMatch[1], 10) : 10;
      let matchedSku = catalogs.find((c: any) => (c.name && lower.includes(c.name.toLowerCase())) || (c.sku && lower.includes(c.sku.toLowerCase())));
      const unit = matchedSku ? (matchedSku.default_unit || matchedSku.unit || 'bags') : 'bags';
      actions.push({
        type: 'material_consumed',
        project_id: projectId,
        project_name: projectName,
        flat_id: matchedFlat ? matchedFlat.id : null,
        material_sku_id: matchedSku ? matchedSku.id : null,
        item_name: matchedSku ? matchedSku.name : 'Cement',
        quantity: qty,
        unit,
        notes: text,
        summary: `Material Consumed: ${qty} ${unit} ${matchedSku ? matchedSku.name : 'Cement'}`,
      });
    }

    // 5. Check for Material Requisition (Request)
    const isRequest = lower.includes('lagbe') || lower.includes('need') || lower.includes('order') || lower.includes('chai');
    if (isRequest && !isConsumed) {
      const qtyMatch = lower.match(/(\d+)\s*(?:bosta|bag|bags|kg|ton|units|বস্তা)?\s*(?:cement|putty|sand|balu|steel)/i);
      const qty = qtyMatch ? parseInt(qtyMatch[1], 10) : 20;
      let matchedSku = catalogs.find((c: any) => (c.name && lower.includes(c.name.toLowerCase())) || (c.sku && lower.includes(c.sku.toLowerCase())));
      const unit = matchedSku ? (matchedSku.default_unit || matchedSku.unit || 'bags') : 'bags';
      actions.push({
        type: 'material_request',
        project_id: projectId,
        project_name: projectName,
        flat_id: matchedFlat ? matchedFlat.id : null,
        material_sku_id: matchedSku ? matchedSku.id : null,
        item_name: matchedSku ? matchedSku.name : 'Cement',
        quantity: qty,
        unit,
        urgency: lower.includes('urgent') ? 'urgent' : 'medium',
        notes: text,
        summary: `Material Requisition: ${qty} ${unit} ${matchedSku ? matchedSku.name : 'Cement'}`,
      });
    }

    // 6. Check for Task if no attendance or consumption, or if specific task terms appear
    const hasTaskTerms = lower.includes('pending') || lower.includes('baaki') || lower.includes('complete') || lower.includes('shesh') || lower.includes('dhalai') || lower.includes('plaster') || lower.includes('putty');
    if (actions.length === 0 || (hasTaskTerms && !isAttendance)) {
      const escapedProjectName = (projectName || '').replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
      const titleWords = text
        .replace(escapedProjectName ? new RegExp(escapedProjectName, 'gi') : '', '')
        .replace(flatNumMatch ? flatNumMatch[0] : '', '')
        .trim();

      actions.push({
        type: 'task',
        project_id: projectId,
        project_name: projectName,
        flat_id: matchedFlat ? matchedFlat.id : null,
        flat_number: matchedFlat ? matchedFlat.flat_number : (flatNumMatch ? flatNumMatch[1] : null),
        title: titleWords.length > 2 ? titleWords : text,
        description: null,
        status: lower.includes('complete') || lower.includes('shesh') ? 'completed' : 'todo',
        summary: `Task: ${titleWords.length > 2 ? titleWords : text}`,
      });
    }

    const first = actions[0] || {};
    return {
      intent: actions.length > 1 ? AssistantIntent.MULTI_ACTION : (first.type || AssistantIntent.UNKNOWN),
      transcription: text,
      project_id: first.project_id || projectId,
      project_name: first.project_name || projectName,
      flat_id: first.flat_id || null,
      flat_number: first.flat_number || null,
      contractor_name: first.contractor_name || null,
      labourers_count: first.labourers_count || 0,
      mistris_count: first.mistris_count || 0,
      maati_kata_count: first.maati_kata_count || 0,
      santras_count: first.santras_count || 0,
      work_description: first.work_description || null,
      title: first.title || null,
      description: first.description || null,
      status: first.status || 'todo',
      material_sku_id: first.material_sku_id || null,
      item_name: first.item_name || null,
      quantity: first.quantity || 0,
      unit: first.unit || null,
      urgency: first.urgency || 'medium',
      actions,
    };
  }

  private generateFriendlyReply(parsed: any): string {
    if (parsed.actions && Array.isArray(parsed.actions) && parsed.actions.length > 0) {
      const lines: string[] = ['Detected the following on-site actions:'];
      for (const act of parsed.actions) {
        if (act.type === 'attendance') {
          const parts: string[] = [];
          if (act.labourers_count) parts.push(`${act.labourers_count} Labour`);
          if (act.mistris_count) parts.push(`${act.mistris_count} Mistri`);
          if (act.santras_count) parts.push(`${act.santras_count} Santras`);
          if (act.maati_kata_count) parts.push(`${act.maati_kata_count} Maati Kata`);
          const workersStr = parts.length > 0 ? parts.join(', ') : 'Headcount';
          lines.push(`• 👷 Attendance: ${workersStr} (${act.contractor_name || 'Contractor'}) at ${act.project_name || 'Site'}`);
        } else if (act.type === 'task') {
          const flatStr = act.flat_number ? ` (Flat ${act.flat_number})` : '';
          lines.push(`• 📋 Task: "${act.title || act.task_title || 'Task'}"${flatStr} at ${act.project_name || 'Site'}`);
        } else if (act.type === 'material_consumed') {
          lines.push(`• 📦 Material Consumed: ${act.quantity || 0} ${act.unit || 'units'} ${act.item_name || 'Material'} at ${act.project_name || 'Site'}`);
        } else if (act.type === 'material_request') {
          lines.push(`• 🚨 Material Requisition: ${act.quantity || 0} ${act.unit || 'units'} ${act.item_name || 'Material'} (Urgency: ${(act.urgency || 'medium').toUpperCase()}) at ${act.project_name || 'Site'}`);
        }
      }
      lines.push('Tap Confirm to record and execute all actions.');
      return lines.join('\n');
    }

    if (parsed.intent === 'attendance') {
      const parts: string[] = [];
      if (parsed.labourers_count) parts.push(`${parsed.labourers_count} Labour`);
      if (parsed.mistris_count) parts.push(`${parsed.mistris_count} Mistri`);
      if (parsed.santras_count) parts.push(`${parsed.santras_count} Santras`);
      if (parsed.maati_kata_count) parts.push(`${parsed.maati_kata_count} Maati Kata`);
      const workersStr = parts.length > 0 ? parts.join(', ') : 'Attendance';
      return `Attendance parsed for ${parsed.project_name || 'Project'} (${parsed.contractor_name || 'Contractor'}): ${workersStr}. Tap confirm to record.`;
    }

    if (parsed.intent === 'task') {
      const flatStr = parsed.flat_number ? ` (Flat ${parsed.flat_number})` : '';
      return `Task parsed for ${parsed.project_name || 'Project'}${flatStr}: "${parsed.title || 'New Task'}". Tap confirm to create.`;
    }

    if (parsed.intent === 'material_consumed') {
      return `Material consumption parsed: ${parsed.quantity || 0} ${parsed.unit || 'units'} of ${parsed.item_name || 'material'}. Tap confirm to record.`;
    }

    if (parsed.intent === 'material_request') {
      return `Material requisition parsed: ${parsed.quantity || 0} ${parsed.unit || 'units'} of ${parsed.item_name || 'material'}. Tap confirm to submit.`;
    }

    return `Could not fully understand the entry. Please review and clarify.`;
  }

  /**
   * One-tap Confirmation & Atomic Execution of single or multiple actions
   */
  async executeMessage(messageId: string, user: { id: string; name?: string; role?: string }): Promise<AssistantMessage> {
    const message = await this.messageRepository.findOne(buildIdFilter(messageId));
    if (!message) {
      throw new NotFoundException('Assistant message not found');
    }

    const isPrivileged = user.role === 'admin' || user.role === 'super_admin';
    if (message.user_id && user.id && message.user_id !== user.id && !isPrivileged) {
      throw new ForbiddenException('You can only execute your own assistant actions');
    }

    if (message.execution_status === AssistantExecutionStatus.EXECUTED) {
      return toCleanObject<AssistantMessage>(message);
    }

    const data = message.parsed_data || {};
    const actions: any[] = Array.isArray(data.actions) && data.actions.length > 0
      ? data.actions
      : [{ ...data, type: message.intent }];

    if (user.role === 'viewer') {
      const hasRestrictedAction = actions.some(act => {
        const actionType = act.type || message.intent;
        return (
          actionType === 'attendance' ||
          actionType === AssistantIntent.ATTENDANCE ||
          actionType === 'task' ||
          actionType === AssistantIntent.TASK
        );
      });
      if (hasRestrictedAction) {
        throw new ForbiddenException('Your role does not allow executing attendance or task creations');
      }
    }

    const createdIds: string[] = [];
    const executionSummaries: string[] = [];

    for (const act of actions) {
      const actionType = act.type || message.intent;

      // 1. ATTENDANCE
      if (actionType === 'attendance' || actionType === AssistantIntent.ATTENDANCE) {
        const projId = act.project_id || data.project_id;
        if (projId) {
          await this.attendanceService.createBulk(
            {
              projectId: projId,
              siteAddress: act.project_name || data.project_name || '',
              records: [
                {
                  contractor_name: act.contractor_name || data.contractor_name || 'Contractor',
                  labourers_count: act.labourers_count ?? data.labourers_count ?? 0,
                  mistris_count: act.mistris_count ?? data.mistris_count ?? 0,
                  maati_kata_count: act.maati_kata_count ?? data.maati_kata_count ?? 0,
                  santras_count: act.santras_count ?? data.santras_count ?? 0,
                  work_description: act.work_description || data.work_description || message.raw_input,
                  date: new Date(),
                },
              ],
            },
            user.id,
          );
          executionSummaries.push(`Attendance for ${act.contractor_name || data.contractor_name || 'Contractor'}`);
        }
      }

      // 2. TASK
      else if (actionType === 'task' || actionType === AssistantIntent.TASK) {
        const projId = act.project_id || data.project_id;
        if (projId) {
          const task = await this.tasksService.create(
            {
              title: act.title || act.task_title || data.title || message.raw_input,
              description: act.description || data.description || null,
              status: act.status || act.task_status || data.status || 'todo',
              projectId: projId,
              flatId: act.flat_id || data.flat_id || null,
            },
            user.id,
          );
          if (task?.id) createdIds.push(task.id);
          executionSummaries.push(`Task "${task?.title || act.title || 'New Task'}"`);
        }
      }

      // 3. MATERIAL CONSUMED (- Used) — stock ledger removed; acknowledge without persisting
      else if (actionType === 'material_consumed' || actionType === AssistantIntent.MATERIAL_CONSUMED) {
        const qty = Number(act.quantity || data.quantity || 0);
        if (qty > 0) {
          executionSummaries.push(`Noted usage: ${qty} ${act.unit || data.unit || 'units'} ${act.item_name || 'Material'}`);
        }
      }

      // 4. MATERIAL REQUEST
      else if (actionType === 'material_request' || actionType === AssistantIntent.MATERIAL_REQUEST) {
        const projId = act.project_id || data.project_id;
        const itemName = act.item_name || data.item_name || 'Material Requisition';
        const qty = Number(act.quantity || data.quantity || 1);

        if (projId) {
          const req = await this.materialsService.createRequest(
            {
              project_id: projId,
              flat_id: act.flat_id || data.flat_id || null,
              item_name: itemName,
              material_sku_id: act.material_sku_id || data.material_sku_id || null,
              quantity: qty,
              unit: act.unit || data.unit || 'units',
              urgency: act.urgency || data.urgency || 'medium',
              notes: act.notes || data.notes || message.raw_input,
            },
            user,
          );
          if (req?.id) createdIds.push(req.id);
          executionSummaries.push(`Requisition: ${qty} ${act.unit || data.unit || 'units'} ${itemName}`);
        }
      }
    }

    if (executionSummaries.length === 0) {
      throw new BadRequestException('Cannot execute unrecognized intent: Project or action details missing');
    }

    message.execution_status = AssistantExecutionStatus.EXECUTED;
    message.created_record_id = createdIds[0] || null;
    message.assistant_reply = `✅ Successfully executed:\n• ${executionSummaries.join('\n• ')}`;
    await message.save();
    return toCleanObject<AssistantMessage>(message);
  }

  async cancelMessage(
    messageId: string,
    user?: { id?: string; role?: string },
  ): Promise<AssistantMessage> {
    const message = await this.messageRepository.findOne(buildIdFilter(messageId));
    if (!message) {
      throw new NotFoundException('Assistant message not found');
    }
    const isPrivileged = user?.role === 'admin' || user?.role === 'super_admin';
    if (user?.id && message.user_id && message.user_id !== user.id && !isPrivileged) {
      throw new ForbiddenException('You can only cancel your own assistant actions');
    }
    message.execution_status = AssistantExecutionStatus.CANCELLED;
    message.assistant_reply = '❌ Action cancelled.';
    await message.save();
    return toCleanObject<AssistantMessage>(message);
  }

  /**
   * Get conversational messages for the logged-in user
   */
  async getUserMessages(userId: string, limit = 50): Promise<AssistantMessage[]> {
    const messages = await this.messageRepository
      .find({ user_id: userId })
      .sort({ created_at: -1 })
      .limit(limit)
      .lean()
      .exec();

    return toCleanObjects<AssistantMessage>(messages).reverse();
  }

  /**
   * Supervision Feed for Admin and Super Admin
   * Returns all messages across all workers with optional filters
   */
  async getSupervisionFeed(filters: {
    userId?: string;
    projectId?: string;
    intent?: string;
    status?: string;
    range?: string;
    limit?: number;
  }): Promise<AssistantMessage[]> {
    const query: any = {};

    if (filters.userId) query.user_id = filters.userId;
    if (filters.intent && filters.intent !== 'all') query.intent = filters.intent;
    if (filters.status && filters.status !== 'all') query.execution_status = filters.status;
    if (filters.projectId) query['parsed_data.project_id'] = filters.projectId;

    if (filters.range && filters.range !== 'all') {
      const now = new Date();
      if (filters.range === 'today') {
        const startOfDay = new Date(now.setHours(0, 0, 0, 0));
        query.created_at = { $gte: startOfDay };
      } else if (filters.range === 'week') {
        const startOfWeek = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);
        query.created_at = { $gte: startOfWeek };
      }
    }

    const messages = await this.messageRepository
      .find(query)
      .sort({ created_at: -1 })
      .limit(filters.limit || 100)
      .lean()
      .exec();

    return toCleanObjects<AssistantMessage>(messages);
  }

  // ── AI Construction Workflow & Milestone Generator Agent ──

  async generateWorkflowMilestones(params: {
    projectId: string;
    targetScope?: 'full_project' | 'flat' | 'common_area';
    flatId?: string;
    areaName?: string;
    prompt?: string;
  }): Promise<any> {
    const { projectId, targetScope = 'full_project', flatId, areaName, prompt } = params;

    // Fetch project and flat context
    const project = await this.projectRepository.findOne(buildIdFilter(projectId)).lean().exec();
    let flat: any = null;
    if (flatId) {
      flat = await this.flatRepository.findOne(buildIdFilter(flatId)).lean().exec();
    }

    const projectName = project?.name || 'Construction Project';
    const areaTitle = areaName || (flat ? `Flat ${flat.flat_number}` : 'Whole Project');

    // Try Gemini LLM first
    const apiKey = this.getGeminiApiKey();
    if (apiKey) {
      try {
        const llmResult = await this.callGeminiForWorkflow({
          projectName,
          targetScope,
          areaTitle,
          userPrompt: prompt || '',
          apiKey,
        });
        if (llmResult && llmResult.milestones && llmResult.milestones.length > 0) {
          return {
            source: 'gemini',
            project_id: projectId,
            flat_id: flatId || null,
            area_name: areaTitle,
            milestones: llmResult.milestones,
            summary: llmResult.summary || `AI Generated ${llmResult.milestones.length} construction milestones for ${areaTitle}.`,
          };
        }
      } catch (err) {
        this.logger.warn('Gemini workflow generation failed, falling back to heuristic engine', err);
      }
    }

    // Heuristic Construction Engineering Blueprint Fallback
    const heuristicMilestones = this.generateHeuristicWorkflow(targetScope, areaTitle, prompt);
    return {
      source: 'heuristic_blueprint',
      project_id: projectId,
      flat_id: flatId || null,
      area_name: areaTitle,
      milestones: heuristicMilestones,
      summary: `Standard civil engineering blueprint generated with ${heuristicMilestones.length} milestone phases and detailed subtasks for ${areaTitle}.`,
    };
  }

  private async callGeminiForWorkflow(ctx: {
    projectName: string;
    targetScope: string;
    areaTitle: string;
    userPrompt: string;
    apiKey: string;
  }): Promise<any> {
    const systemPrompt = `You are an expert Chief Civil Engineer and Project Management Agent for real-estate construction.
Your job is to generate a comprehensive, professional milestone and task breakdown with sequential subtasks for a construction project.

Target Project: "${ctx.projectName}"
Target Area / Scope: "${ctx.areaTitle}" (Scope: ${ctx.targetScope})
User Request: "${ctx.userPrompt}"

RULES FOR CONSTRUCTION TASKS & SUBTASKS:
1. Every major task must include granular, realistic subtasks.
   For example, for Marble / Flooring:
   - Material ordering & batch selection
   - Delivery inspection & crack check
   - Surface leveling & screed bed preparation
   - Dry layout, color matching & slab cutting
   - Fixing with polymer adhesive / mortar
   - Epoxy grouting & edge chamfering
   - Multi-stage mirror polishing & crystallization
   - Surface protection with corrugated sheet
2. Cover the scope thoroughly right from preparation to inspection/handover.
3. Return STRICTLY valid JSON adhering to this schema:
{
  "summary": "Brief 1-sentence overview of the generated workflow",
  "milestones": [
    {
      "milestone_id": "unique_slug",
      "milestone_name": "Human-friendly Phase Name",
      "tasks": [
        {
          "title": "Task title",
          "description": "Short description of standards/specs",
          "subtasks": [
            "Subtask 1",
            "Subtask 2",
            "Subtask 3"
          ]
        }
      ]
    }
  ]
}`;

    const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${ctx.apiKey}`;
    const response = await fetch(url, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        contents: [
          {
            role: 'user',
            parts: [{ text: systemPrompt }],
          },
        ],
        generationConfig: {
          temperature: 0.2,
          responseMimeType: 'application/json',
        },
      }),
    });

    if (!response.ok) return null;
    const data = await response.json();
    const content = data?.candidates?.[0]?.content?.parts?.[0]?.text;
    return content ? JSON.parse(content) : null;
  }

  private generateHeuristicWorkflow(scope: string, areaTitle: string, prompt?: string): any[] {
    const lowerPrompt = (prompt || '').toLowerCase();

    // Check if specifically asking for marble / flooring
    if (lowerPrompt.includes('marble') || lowerPrompt.includes('tile') || lowerPrompt.includes('flooring')) {
      return [
        {
          milestone_id: 'flooring_marble',
          milestone_name: 'Flooring, Tiling & Marble Work',
          tasks: [
            {
              title: `Living & Dining Italian Marble Flooring - ${areaTitle}`,
              description: 'Imported Dyna/Bottochino Italian marble installation with 5-stage polish',
              subtasks: [
                'Material selection, sample approval & slab ordering',
                'Delivery verification, thickness calibration & crack inspection',
                'Base floor cleaning, screed leveling & slope verification',
                'Dry layout, grain alignment & precision cutting',
                'Fitting with white cement polymer modified mortar',
                'Epoxy resin joint filling & paper tape masking',
                '5-stage diamond abrasives water polish & crystallization',
                'Surface protection with plastic film and corrugated sheets',
              ],
            },
            {
              title: `Kitchen Granite Platform & Dado Tiling - ${areaTitle}`,
              description: 'Black Galaxy granite counter with 2ft glazed wall tiles',
              subtasks: [
                'Granite slab measurement, sink cutout & edge molding',
                'Support brick masonry & counter slab installation',
                'Kitchen wall dado tile dry alignment',
                'Tile fixing with tile adhesive & anti-fungal grouting',
              ],
            },
            {
              title: `Bathroom Anti-Skid Floor & Wall Tiles - ${areaTitle}`,
              description: 'Vitrified anti-skid floor tiles and full height wall tiles',
              subtasks: [
                'Waterproofing ponding test approval (48 hours)',
                'Drain trap gradient screed slope setting',
                'Wall tile installation up to ceiling level',
                'Anti-skid floor tile laying & epoxy grouting',
              ],
            },
          ],
        },
      ];
    }

    if (scope === 'flat') {
      return [
        {
          milestone_id: 'mep_rough_in',
          milestone_name: 'Concealed MEP & Waterproofing',
          tasks: [
            {
              title: `Concealed Electrical Conduits - ${areaTitle}`,
              description: 'Wall chasing, PVC heavy conduits, metal back boxes for modular switches',
              subtasks: [
                'Wall chasing according to electrical architectural layout',
                'Heavy-duty PVC conduit fixing & saddle clamping',
                'Modular GI back boxes installation with level check',
                'Concealed wire pulling (1.5, 2.5, 4 sq mm Finolex cables)',
              ],
            },
            {
              title: `Concealed Plumbing & Toilet Waterproofing - ${areaTitle}`,
              description: 'CPVC hot/cold water supply and drainage pipe rough-in',
              subtasks: [
                'Toilet & balcony concrete surface cleaning & crack repair',
                '2-coat polymer modified cementitious waterproofing application',
                '48-hour water ponding test & sign-off',
                'CPVC water inlet & SWR drainage pipeline installation',
              ],
            },
          ],
        },
        {
          milestone_id: 'flooring_finishing',
          milestone_name: 'Flooring & Marble Pipeline',
          tasks: [
            {
              title: `Italian Marble / Vitrified Flooring - ${areaTitle}`,
              description: 'Living, bedrooms and passage flooring',
              subtasks: [
                'Material ordering & delivery verification',
                'Base screed preparation & leveling',
                'Dry lay cutting & slab matching',
                'Mortar fitting & expansion joints',
                'Grouting, multi-stage diamond polishing & protection',
              ],
            },
          ],
        },
        {
          milestone_id: 'doors_windows',
          milestone_name: 'Doors, Windows & Carpentry',
          tasks: [
            {
              title: `Door Frames & Window Installation - ${areaTitle}`,
              description: 'Teak/Sal wood door frames and UPVC sliding windows',
              subtasks: [
                'Door frame holdfast fixing with concrete packing',
                'UPVC window track framing & silicone sealing',
                'Flush door shutters sizing & hinge mortising',
                'Door locks, tower bolts & stopper fitting',
              ],
            },
          ],
        },
        {
          milestone_id: 'painting_final',
          milestone_name: 'Painting & Final Snagging',
          tasks: [
            {
              title: `Interior Painting - ${areaTitle}`,
              description: 'Primer, putty, sanding and 2 coats premium emulsion',
              subtasks: [
                'Wall surface sanding & deep cleaning',
                'Water-based interior primer coat',
                '2 coats acrylic wall putty & 220-grit sanding',
                'First coat premium acrylic emulsion',
                'Final coat paint after electrical plate fitting',
              ],
            },
            {
              title: `Final Snag List Clearing & Handover - ${areaTitle}`,
              description: 'Deep acid-free chemical cleaning and snag audit',
              subtasks: [
                'Tile & window chemical cleaning & stain removal',
                'Plumbing tap pressure & drainage test',
                'Electrical switch & earthing continuity test',
                'Snag checklist verification & key handover',
              ],
            },
          ],
        },
      ];
    }

    if (scope === 'common_area') {
      return [
        {
          milestone_id: 'common_infrastructure',
          milestone_name: `${areaTitle} Infrastructure & Civil`,
          tasks: [
            {
              title: `${areaTitle} Structural & Civil Prep`,
              description: 'Structural inspection, concrete leveling and base civil works',
              subtasks: [
                'Area clearance, debris removal & surface inspection',
                'Base concrete repairs & leveling screed',
                'Waterproofing / protective coating application',
                'Electrical lighting conduits & cabling',
              ],
            },
            {
              title: `${areaTitle} Equipment / Finishes Installation`,
              description: 'Core facility installation and MEP connections',
              subtasks: [
                'Material & equipment delivery & staging',
                'Mechanical / architectural fixture installation',
                'Safety compliance testing & signage mounting',
                'Final commission inspection & sign-off',
              ],
            },
          ],
        },
      ];
    }

    // Default: Full Project Lifecycle (Foundation to Completion)
    return [
      {
        milestone_id: 'foundation_substructure',
        milestone_name: 'Phase 1: Foundation & Substructure',
        tasks: [
          {
            title: 'Site Clearance & Soil Excavation',
            description: 'Site leveling, center-line marking, and mechanical earth excavation',
            subtasks: [
              'Topsoil stripping, site boundary demarcation & benchmark setup',
              'Center-line layout marking with total station',
              'JCB mechanical earth excavation to design depth',
              'Bottom trench dressing & manual compaction',
            ],
          },
          {
            title: 'PCC, Footing Rebar & Foundation Casting',
            description: 'Plain cement concrete bed and reinforced isolated/raft footings',
            subtasks: [
              'PCC (1:4:8) 100mm bed casting & curing',
              'Footing rebar cage fabrication (Fe550D TMT) & placement',
              'Shuttering shutter plates fixing & support bracing',
              'RMC M25 foundation concrete pouring & vibrator compaction',
              'Plinth beam rebar tying, shuttering & casting',
              'Earth backfilling in layers & mechanical ramming',
            ],
          },
        ],
      },
      {
        milestone_id: 'rcc_superstructure',
        milestone_name: 'Phase 2: RCC Superstructure',
        tasks: [
          {
            title: 'Columns Rebar & Casting',
            description: 'Floor columns shuttering, rebar tying and vertical casting',
            subtasks: [
              'Column starter marking & rebar lap tying',
              'Column shuttering fixing with plumb alignment',
              'M25 concrete casting with needle vibrator',
              'De-shuttering & hessian cloth wet curing (14 days)',
            ],
          },
          {
            title: 'Beam, Slab Shuttering & Casting',
            description: 'Suspended floor slab staging, beam rebar and concrete slab casting',
            subtasks: [
              'Cup-lock staging & waterproof ply slab shuttering',
              'Beam reinforcement fabrication & bottom/side cover blocks',
              'Slab rebar mesh tying & electrical conduit embedding',
              'Pre-pour structural engineer inspection & sign-off',
              'Monolithic slab casting & continuous ponding water curing',
            ],
          },
        ],
      },
      {
        milestone_id: 'masonry_brickwork',
        milestone_name: 'Phase 3: Masonry & Civil Works',
        tasks: [
          {
            title: 'External Walls & Internal Partitions',
            description: 'AAC blocks / 10-inch red brick external walls and 5-inch internal walls',
            subtasks: [
              'Brick wetting & cement mortar 1:6 preparation',
              'External wall masonry up to sill level',
              'Reinforced RCC lintel & chajja casting',
              'Wall masonry up to slab soffit & joint racking',
            ],
          },
        ],
      },
      {
        milestone_id: 'mep_rough_ins',
        milestone_name: 'Phase 4: Concealed MEP & Waterproofing',
        tasks: [
          {
            title: 'Concealed Electrical & Plumbing Pipelines',
            description: 'Electrical conduits, bathroom water supply and drainage lines',
            subtasks: [
              'Wall groove chasing for conduits & plumbing pipes',
              'PVC conduit laying & metal switch box fixing',
              'CPVC/UPVC water distribution & drainage piping',
              'Hydrostatic pipe pressure test at 10 kg/cm2',
              'Sunken slab waterproofing & 48-hour ponding test',
            ],
          },
        ],
      },
      {
        milestone_id: 'plastering_works',
        milestone_name: 'Phase 5: Internal & External Plastering',
        tasks: [
          {
            title: 'Internal Wall Plastering & Ceiling Punning',
            description: '12mm cement mortar 1:4 plaster with smooth sponge finish',
            subtasks: [
              'Chicken wire mesh fixing on RCC-masonry joints',
              'Bull marks level reference setup on all walls',
              '12mm cement plaster application & straight-edge leveling',
              'Curing twice daily for minimum 10 days',
            ],
          },
          {
            title: 'External Double-Coat Waterproof Plaster',
            description: '20mm double coat external plaster with integral waterproofing compound',
            subtasks: [
              'External scaffolding erection & safety net fixing',
              'Rough base coat 12mm with waterproofing liquid',
              'Finish coat 8mm with sand-faced texture',
              'Water curing for 14 days',
            ],
          },
        ],
      },
      {
        milestone_id: 'flooring_tiling',
        milestone_name: 'Phase 6: Flooring, Tiling & Marble Work',
        tasks: [
          {
            title: 'Marble & Vitrified Floor Tiling',
            description: 'Precision cutting, fitting and polishing across all units and lobbies',
            subtasks: [
              'Material ordering, shade selection & delivery inspection',
              'Base screed preparation & laser level checking',
              'Dry lay matching & wet diamond blade cutting',
              'Fitting with polymer adhesive / cement mortar',
              'Epoxy resin grouting & edge chamfering',
              'Multi-stage diamond polish & crystallization',
              'Surface protection with plastic film and corrugated boards',
            ],
          },
        ],
      },
      {
        milestone_id: 'doors_carpentry',
        milestone_name: 'Phase 7: Doors, Windows & Carpentry',
        tasks: [
          {
            title: 'Doors, Sliding Windows & Hardware Fitting',
            description: 'Wood frames, flush doors, sliding windows, and security locks',
            subtasks: [
              'Door frame fixing & concrete anchoring',
              'UPVC/Aluminum sliding window frames & toughened glass fitting',
              'Laminated door shutters hanging & mortise lock installation',
            ],
          },
        ],
      },
      {
        milestone_id: 'mep_finishing',
        milestone_name: 'Phase 8: MEP & Sanitary Finishing',
        tasks: [
          {
            title: 'Electrical Wiring, Switches & Fixtures',
            description: 'Wire pulling, modular switch plates, DB dressing, light fittings',
            subtasks: [
              'Copper wire pulling through conduits',
              'Distribution board wiring, MCB & RCCB connection',
              'Modular switch plates, sockets & fan installations',
            ],
          },
          {
            title: 'Sanitary Ware & CP Fixture Installation',
            description: 'Wall hung commodes, wash basins, diverters, faucets',
            subtasks: [
              'Wall hung WC flush tank & commode mounting',
              'CP taps, angle valves, health faucets & shower heads fixing',
              'Plumbing water flow and leak-proof testing',
            ],
          },
        ],
      },
      {
        milestone_id: 'painting_coatings',
        milestone_name: 'Phase 9: Painting & Weather Coatings',
        tasks: [
          {
            title: 'Interior & Exterior Painting',
            description: 'Wall putty, primer, emulsion, and exterior weather shield paint',
            subtasks: [
              'Internal walls acrylic primer coat',
              '2 coats wall putty & orbital machine sanding',
              '2 coats premium interior emulsion paint',
              '2 coats exterior acrylic weather-proof paint',
            ],
          },
        ],
      },
      {
        milestone_id: 'handover_snagging',
        milestone_name: 'Phase 10: Cleaning, Snagging & Handover',
        tasks: [
          {
            title: 'Deep Cleaning, Snag Clearing & Final Handover',
            description: 'Full facility chemical cleaning, snag clearance, and client handover',
            subtasks: [
              'Debris disposal & deep post-construction chemical wash',
              'Detailed snag list audit (doors, taps, electrical, tiles)',
              'Snag clearance & touch-up painting',
              'Client inspection, warranty handover & key delivery',
            ],
          },
        ],
      },
    ];
  }

  async applyWorkflowMilestones(
    params: {
      projectId: string;
      flatId?: string;
      areaName?: string;
      milestones: any[];
    },
    userId?: string,
  ): Promise<any[]> {
    const { projectId, flatId, areaName, milestones } = params;
    if (!milestones || !milestones.length) return [];

    const tasksToCreate: any[] = [];
    for (const [idx, m] of milestones.entries()) {
      const milestoneName = m.milestone_name || m.name || 'Phase';
      let milestoneId = m.milestone_id || m.id;

      try {
        const createdMilestone = await this.milestonesService.create(
          projectId,
          {
            title: milestoneName,
            description: m.description || null,
            order: idx + 1,
            status: 'in_progress',
          },
          userId,
        );
        milestoneId = createdMilestone.id;
      } catch (e) {
        if (!milestoneId) milestoneId = randomUUID();
      }

      for (const t of (m.tasks || [])) {
        tasksToCreate.push({
          projectId,
          flatId: flatId || null,
          areaType: flatId ? 'flat' : (areaName ? 'common_area' : 'project'),
          areaName: areaName || null,
          milestoneId,
          milestoneName,
          title: t.title,
          description: t.description || null,
          status: 'todo',
          subtasks: Array.isArray(t.subtasks)
            ? t.subtasks.map((st: any, sIdx: number) => ({
                id: randomUUID(),
                title: typeof st === 'string' ? st : (st.title || ''),
                status: 'todo',
                order: sIdx + 1,
              }))
            : [],
        });
      }
    }

    return this.tasksService.batchCreateTasks(tasksToCreate, userId);
  }

  // ── AI Task Subtask Decomposition Agent ──

  async generateTaskSubtasks(params: {
    taskTitle: string;
    taskDescription?: string;
    milestoneName?: string;
    areaName?: string;
  }): Promise<{ subtasks: string[]; summary?: string; source: string }> {
    const title = (params.taskTitle || '').trim();
    if (!title) {
      throw new BadRequestException('Task title is required to generate subtasks');
    }

    const apiKey = this.getGeminiApiKey();
    if (apiKey) {
      try {
        const systemPrompt = `You are an expert Chief Construction Site Planning Agent.
Break down this construction task into a logical, sequential list of actionable field subtasks (typically 4 to 8 steps).

Task Title: "${title}"
Task Description: "${params.taskDescription || 'N/A'}"
Milestone / Phase: "${params.milestoneName || 'General Civil'}"
Area / Location: "${params.areaName || 'Site'}"

RULES:
1. Return realistic, sequential steps covering preparation, material inspection, execution, quality check, and finishing/cleanup.
2. Keep each subtask concise (under 12 words).
3. Return STRICTLY valid JSON with no markdown wrapping:
{
  "subtasks": [
    "Subtask 1",
    "Subtask 2",
    "Subtask 3"
  ],
  "summary": "Brief 1-sentence note"
}`;

        const url = `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${apiKey}`;
        const response = await fetch(url, {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents: [
              {
                role: 'user',
                parts: [{ text: systemPrompt }],
              },
            ],
            generationConfig: {
              temperature: 0.2,
              responseMimeType: 'application/json',
            },
          }),
        });

        if (response.ok) {
          const data = await response.json();
          const content = data?.candidates?.[0]?.content?.parts?.[0]?.text;
          if (content) {
            const parsed = JSON.parse(content);
            if (Array.isArray(parsed.subtasks) && parsed.subtasks.length > 0) {
              return {
                subtasks: parsed.subtasks.map((s: any) => String(s).trim()).filter(Boolean),
                summary: parsed.summary || `AI generated ${parsed.subtasks.length} subtasks for ${title}.`,
                source: 'gemini',
              };
            }
          }
        }
      } catch (err) {
        this.logger.warn('Gemini task subtask generation failed, falling back to heuristic engine', err);
      }
    }

    // Heuristic Fallback
    const heuristic = this.generateHeuristicTaskSubtasks(title, params.taskDescription, params.milestoneName);
    return {
      subtasks: heuristic,
      summary: `Civil engineering standard breakdown generated with ${heuristic.length} subtasks.`,
      source: 'heuristic_civil_rules',
    };
  }

  private generateHeuristicTaskSubtasks(title: string, desc?: string, milestone?: string): string[] {
    const combined = `${title} ${desc || ''} ${milestone || ''}`.toLowerCase();

    if (combined.includes('marble') || combined.includes('tile') || combined.includes('flooring') || combined.includes('granite')) {
      return [
        'Base floor surface cleaning & screed bed leveling',
        'Material inspection, batch shade matching & dry layout',
        'Precision cutting & edge chamfering',
        'Mortar bed application with polymer bonding agent',
        'Laying slabs/tiles with laser level check',
        'Joint epoxy grouting & edge sealing',
        'Multi-stage diamond grinding & mirror polishing',
        'Corrugated sheet surface protection',
      ];
    }

    if (combined.includes('plumb') || combined.includes('pipe') || combined.includes('sanitary') || combined.includes('drain') || combined.includes('cpvc')) {
      return [
        'Pipeline routing & wall chasing line marking',
        'Cutting chases & fixing CPVC/UPVC pipes',
        'Drain waste vent (DWV) piping & P-trap installation',
        'Hydraulic pressure test for 24 hours (leak inspection)',
        'Plaster packing & conduit concealment',
        'Sanitaryware fixture & CP fittings installation',
        'Final flow & drainage check',
      ];
    }

    if (combined.includes('electr') || combined.includes('wire') || combined.includes('conduit') || combined.includes('switch') || combined.includes('light')) {
      return [
        'Conduit routing & back-box location marking',
        'Wall chasing & PVC conduit embedding',
        'Concealed metal box installation with level check',
        'FRLS multi-strand copper wire pulling',
        'DB dressing, neutral links & MCB termination',
        'Switch plate, socket & luminaire installation',
        'Earth continuity & megger insulation testing',
      ];
    }

    if (combined.includes('waterproof') || combined.includes('damp') || combined.includes('seep') || combined.includes('terrace')) {
      return [
        'Surface chipping, cleaning & pressure washing',
        'Crack V-grooving & polymer modified mortar fillet',
        'Penetrating elastomeric primer coat application',
        '2-coat waterproofing chemical membrane with mesh',
        'Ponding test for 72 hours (water level retention check)',
        'Protective screed concrete casting',
      ];
    }

    if (combined.includes('brick') || combined.includes('masonry') || combined.includes('block') || combined.includes('aac')) {
      return [
        'Wall line layout marking on floor slab',
        'Base mortar bed application with level check',
        'Block / brick laying with polymer mortar adhesive',
        'Embedding GI ties at column-beam junctions',
        'Casting RCC sill bands & lintel beams',
        'Top gap packing with non-shrink grout',
        'Curing management for 7-10 days',
      ];
    }

    if (combined.includes('plaster') || combined.includes('render')) {
      return [
        'Concrete surface hacking & water pressure cleaning',
        'Chicken wire mesh fixing at brick-concrete joints',
        'Level button (bull mark) fixing with plumb bob',
        'Bonding slurry application',
        '12-15mm cement-sand plaster application',
        'Float & sponge finishing with true right angles',
        'Water curing for 10-14 days',
      ];
    }

    if (combined.includes('paint') || combined.includes('putty') || combined.includes('emulsion') || combined.includes('primer')) {
      return [
        'Surface sanding, dust cleaning & defect patching',
        'Water-thinnable primer coat application',
        '2 coats of white acrylic wall putty application',
        'Fine grit sandpaper smoothing between coats',
        'Basecoat primer application over dried putty',
        'First coat of premium emulsion paint',
        'Inspection touch-up under halogen light & final finish coat',
      ];
    }

    if (combined.includes('shutter') || combined.includes('rebar') || combined.includes('slab') || combined.includes('concrete') || combined.includes('column') || combined.includes('pour')) {
      return [
        'Shuttering plate alignment & heavy-duty prop bracing',
        'Mould-release shuttering oil coating',
        'Steel reinforcement rebar binding as per structural drawings',
        'Cover block placement (bottom & sides)',
        'Pre-pour structural inspection clearance & sign-off',
        'Concrete pouring with needle vibrator compaction',
        'Slump test & cube test sampling',
        'Wet burlap curing management for 14 days',
      ];
    }

    if (combined.includes('door') || combined.includes('window') || combined.includes('wood') || combined.includes('glass') || combined.includes('upvc')) {
      return [
        'Opening masonry dimension & plumb verification',
        'Frame fixing with heavy-duty anchor fasteners',
        'PU expanding foam gap filling & silicone weather sealing',
        'Door shutter hanging & hinge alignment',
        'Hardware, handles & mortise lock fixing',
        'Smooth swing, latching & draft clearance testing',
      ];
    }

    // Standard general construction task breakdown
    return [
      'Site preparation, safety barriers & tool inspection',
      'Material requisition, delivery & quality verification',
      'Initial layout marking & reference datum setup',
      'Execution of primary construction work',
      'Quality checklist inspection against specifications',
      'Snagging touch-ups & corrective repairs',
      'Debris disposal, site housekeeping & supervisor sign-off',
    ];
  }
}
