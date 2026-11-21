import { Injectable, Logger } from '@nestjs/common';
import PDFDocument from 'pdfkit';

export interface PoPdfData {
  poNumber: string;
  projectName: string;
  projectLocation?: string;
  itemName: string;
  category?: string;
  quantity: number;
  unit: string;
  expectedUnitRate?: number;
  urgency?: string;
  notes?: string;
  requiredBy?: Date | string;
  vendorName?: string;
  vendorPhone?: string;
  vendorGstin?: string;
  approvedByName?: string;
  approvedAt?: Date | string;
}

@Injectable()
export class PoPdfService {
  private readonly logger = new Logger(PoPdfService.name);

  async generatePurchaseOrderPdf(data: PoPdfData): Promise<Buffer> {
    return new Promise<Buffer>((resolve, reject) => {
      try {
        const doc = new PDFDocument({
          size: 'A4',
          margin: 40,
        });

        const buffers: Buffer[] = [];
        doc.on('data', buffers.push.bind(buffers));
        doc.on('end', () => {
          const pdfData = Buffer.concat(buffers);
          resolve(pdfData);
        });
        doc.on('error', (err) => {
          this.logger.error('Error generating PO PDF:', err);
          reject(err);
        });

        const primaryColor = '#16324F'; // Deep Navy
        const accentColor = '#D79A45'; // Warm Amber
        const textColor = '#162235';
        const mutedColor = '#66758B';

        // ── 1. Header Banner ──
        doc.rect(40, 40, 515, 60).fill(primaryColor);
        doc.fillColor('#FFFFFF').fontSize(20).font('Helvetica-Bold').text('SITESYNC', 55, 52);
        doc.fontSize(10).font('Helvetica').fillColor('#E2E8F0').text('Construction Materials & Job-Site Procurement', 55, 76);

        doc.fillColor('#FFFFFF').fontSize(16).font('Helvetica-Bold').text('PURCHASE ORDER', 360, 52, { align: 'right', width: 180 });
        doc.fontSize(11).font('Helvetica-Bold').fillColor(accentColor).text(data.poNumber, 360, 75, { align: 'right', width: 180 });

        doc.moveDown(3);

        // ── 2. Metadata & Details Grid ──
        const topY = 115;
        // Project & Delivery Box
        doc.roundedRect(40, topY, 250, 95, 6).strokeColor('#CBD5E1').stroke();
        doc.rect(40, topY, 250, 22).fill('#F1F5F9');
        doc.fillColor(primaryColor).fontSize(10).font('Helvetica-Bold').text('DELIVERY SITE DETAILS', 50, topY + 6);

        doc.fillColor(textColor).fontSize(10).font('Helvetica-Bold').text(data.projectName, 50, topY + 30);
        doc.fontSize(9).font('Helvetica').fillColor(mutedColor).text(data.projectLocation || 'Job-Site Location Specified On-Site', 50, topY + 46, { width: 230 });
        const dateStr = data.approvedAt ? new Date(data.approvedAt).toLocaleDateString('en-IN') : new Date().toLocaleDateString('en-IN');
        doc.fillColor(textColor).fontSize(8).font('Helvetica').text(`Order Date: ${dateStr}`, 50, topY + 75);

        // Vendor Box
        doc.roundedRect(305, topY, 250, 95, 6).strokeColor('#CBD5E1').stroke();
        doc.rect(305, topY, 250, 22).fill('#F1F5F9');
        doc.fillColor(primaryColor).fontSize(10).font('Helvetica-Bold').text('SUPPLIER / VENDOR DETAILS', 315, topY + 6);

        doc.fillColor(textColor).fontSize(10).font('Helvetica-Bold').text(data.vendorName || 'Designated Material Supplier', 315, topY + 30);
        if (data.vendorPhone) {
          doc.fontSize(9).font('Helvetica').fillColor(mutedColor).text(`Phone: ${data.vendorPhone}`, 315, topY + 46);
        }
        if (data.vendorGstin) {
          doc.fontSize(9).font('Helvetica').fillColor(mutedColor).text(`GSTIN: ${data.vendorGstin}`, 315, topY + 60);
        }
        const reqByStr = data.requiredBy ? new Date(data.requiredBy).toLocaleDateString('en-IN') : 'Immediate Delivery';
        doc.fillColor(accentColor).fontSize(8).font('Helvetica-Bold').text(`Target Delivery: ${reqByStr}`, 315, topY + 75);

        // ── 3. Items Table ──
        const tableY = 225;
        doc.rect(40, tableY, 515, 24).fill(primaryColor);
        doc.fillColor('#FFFFFF').fontSize(9).font('Helvetica-Bold');
        doc.text('#', 50, tableY + 7);
        doc.text('ITEM DESCRIPTION', 80, tableY + 7);
        doc.text('CATEGORY', 250, tableY + 7);
        doc.text('QTY & UNIT', 340, tableY + 7);
        doc.text('EST. RATE (INR)', 430, tableY + 7, { width: 60, align: 'right' });
        doc.text('EST. TOTAL', 495, tableY + 7, { width: 50, align: 'right' });

        // Line Item Row
        const rowY = tableY + 24;
        doc.rect(40, rowY, 515, 30).fill('#FFFFFF');
        doc.rect(40, rowY, 515, 30).strokeColor('#E2E8F0').stroke();

        doc.fillColor(textColor).fontSize(9).font('Helvetica');
        doc.text('1', 50, rowY + 10);
        doc.font('Helvetica-Bold').text(data.itemName, 80, rowY + 10);
        doc.font('Helvetica').fillColor(mutedColor).text(data.category || 'Construction', 250, rowY + 10);
        doc.fillColor(textColor).font('Helvetica-Bold').text(`${data.quantity} ${data.unit}`, 340, rowY + 10);

        const rate = data.expectedUnitRate || 0;
        const total = rate > 0 ? (rate * data.quantity) : 0;
        doc.font('Helvetica').text(rate > 0 ? `₹${rate.toLocaleString('en-IN')}` : 'Market', 430, rowY + 10, { width: 60, align: 'right' });
        doc.font('Helvetica-Bold').text(total > 0 ? `₹${total.toLocaleString('en-IN')}` : 'TBD', 495, rowY + 10, { width: 50, align: 'right' });

        // Total Row
        const totalY = rowY + 30;
        doc.rect(40, totalY, 515, 26).fill('#F8FAFC');
        doc.rect(40, totalY, 515, 26).strokeColor('#CBD5E1').stroke();
        doc.fillColor(primaryColor).fontSize(10).font('Helvetica-Bold');
        doc.text('Estimated Purchase Total (Excl. Freight / Taxes):', 230, totalY + 8);
        doc.fillColor(accentColor).fontSize(11).text(total > 0 ? `₹${total.toLocaleString('en-IN')}` : 'To Be Billed', 450, totalY + 8, { width: 95, align: 'right' });

        // ── 4. Special Instructions & Gate Check Policy ──
        const policyY = totalY + 45;
        doc.roundedRect(40, policyY, 515, 110, 6).fill('#FEF9C3').strokeColor('#FDE047').stroke();
        doc.fillColor('#854D0E').fontSize(10).font('Helvetica-Bold').text('MANDATORY JOB-SITE GATE CHECK & DELIVERY PROTOCOL', 55, policyY + 10);

        doc.fillColor('#713F12').fontSize(8.5).font('Helvetica');
        doc.text('1. Delivery challan or formal GST invoice must physically accompany the vehicle upon arrival.', 55, policyY + 28);
        doc.text('2. 2-Photo Gate Verification is mandatory: Site manager will take Photo 1 (Challan) and Photo 2 (Unloaded/Truck).', 55, policyY + 44);
        doc.text('3. Any cracked, broken, or sub-standard material will be logged as damaged and deducted from final bill.', 55, policyY + 60);
        if (data.notes) {
          doc.font('Helvetica-Bold').text(`Order Notes: ${data.notes}`, 55, policyY + 78, { width: 480 });
        }

        // ── 5. Authorization Signatures ──
        const sigY = 660;
        doc.strokeColor('#CBD5E1').lineWidth(1).moveTo(60, sigY).lineTo(220, sigY).stroke();
        doc.fillColor(textColor).fontSize(9).font('Helvetica-Bold').text(data.approvedByName || 'SiteSync Purchasing Admin', 60, sigY + 6);
        doc.fontSize(8).font('Helvetica').fillColor(mutedColor).text('Authorized Company Approver', 60, sigY + 18);

        doc.strokeColor('#CBD5E1').lineWidth(1).moveTo(340, sigY).lineTo(500, sigY).stroke();
        doc.fillColor(textColor).fontSize(9).font('Helvetica-Bold').text('Material Supplier / Transporter', 340, sigY + 6);
        doc.fontSize(8).font('Helvetica').fillColor(mutedColor).text('Received & Accepted Delivery Terms', 340, sigY + 18);

        // Footer
        doc.fontSize(7).font('Helvetica').fillColor(mutedColor).text(
          `Generated automatically by SiteSync Platform on ${new Date().toISOString()} • Confidential Internal Procurement Document`,
          40,
          770,
          { align: 'center', width: 515 },
        );

        doc.end();
      } catch (err) {
        reject(err);
      }
    });
  }
}
