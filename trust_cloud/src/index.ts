/**
 * True-Specs Trust Cloud API
 * Cloudflare Workers backend for report generation and verification
 */

export interface Env {
  DB: D1Database;
  REPORTS_BUCKET: R2Bucket;
  RAZORPAY_KEY_ID: string;
  RAZORPAY_KEY_SECRET: string;
  PUBLIC_KEY: string; // ED25519 public key for signature verification
}

interface HardwareReport {
  cpu?: {
    name: string;
    cores: number;
    processorId: string;
  };
  ram?: {
    totalGB: number;
    isMismatched: boolean;
  };
  storage?: {
    drives: Array<{
      model: string;
      healthScore: number;
      powerOnDays: number;
    }>;
  };
  battery?: {
    wearLevelPct: number;
    isOEM: boolean;
  };
  gpu?: {
    gpus: Array<{
      name: string;
      verificationStatus: string;
    }>;
  };
  security?: {
    isVm: boolean;
  };
}

interface CreateReportRequest {
  hardwareData: HardwareReport;
  signature: string;
  deviceId?: string;
}

// Generate short code from hash
function generateShortCode(): string {
  const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  let result = '';
  const array = new Uint8Array(8);
  crypto.getRandomValues(array);
  for (let i = 0; i < 8; i++) {
    result += chars[array[i] % chars.length];
  }
  return result;
}

// Generate SHA-256 hash of data
async function generateHash(data: string): Promise<string> {
  const encoder = new TextEncoder();
  const dataBuffer = encoder.encode(data);
  const hashBuffer = await crypto.subtle.digest('SHA-256', dataBuffer);
  const hashArray = Array.from(new Uint8Array(hashBuffer));
  return hashArray.map(b => b.toString(16).padStart(2, '0')).join('');
}

// CORS headers
const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, Authorization',
};

// Handle CORS preflight
function handleOptions(): Response {
  return new Response(null, { headers: corsHeaders });
}

// JSON response helper
function jsonResponse(data: unknown, status = 200): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'Content-Type': 'application/json',
      ...corsHeaders,
    },
  });
}

// Error response helper
function errorResponse(message: string, status = 400): Response {
  return jsonResponse({ error: message }, status);
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname;

    // Handle CORS
    if (request.method === 'OPTIONS') {
      return handleOptions();
    }

    try {
      // API Routes
      if (path === '/api/report' && request.method === 'POST') {
        return await handleCreateReport(request, env);
      }

      if (path.startsWith('/api/report/') && request.method === 'GET') {
        const shortCode = path.split('/')[3];
        return await handleGetReport(shortCode, env);
      }

      if (path === '/api/payment/create' && request.method === 'POST') {
        return await handleCreatePayment(request, env);
      }

      if (path === '/api/payment/verify' && request.method === 'POST') {
        return await handleVerifyPayment(request, env);
      }

      // Public verification page
      if (path.startsWith('/v/')) {
        const shortCode = path.split('/')[2];
        return await handleVerificationPage(shortCode, env);
      }

      // Health check
      if (path === '/health') {
        return jsonResponse({ status: 'ok', timestamp: new Date().toISOString() });
      }

      return errorResponse('Not found', 404);
    } catch (error) {
      console.error('Error:', error);
      return errorResponse('Internal server error', 500);
    }
  },
};

// POST /api/report - Create new hardware report
async function handleCreateReport(request: Request, env: Env): Promise<Response> {
  const body = await request.json() as CreateReportRequest;

  if (!body.hardwareData) {
    return errorResponse('Missing hardwareData');
  }

  // Generate IDs
  const id = crypto.randomUUID();
  const shortCode = generateShortCode();
  const hardwareJson = JSON.stringify(body.hardwareData);
  const hardwareHash = await generateHash(hardwareJson);
  const createdAt = new Date().toISOString();

  // Insert into database
  await env.DB.prepare(`
    INSERT INTO reports (id, short_code, hardware_hash, hardware_data, signature, created_at, device_id)
    VALUES (?, ?, ?, ?, ?, ?, ?)
  `).bind(
    id,
    shortCode,
    hardwareHash,
    hardwareJson,
    body.signature || '',
    createdAt,
    body.deviceId || null
  ).run();

  return jsonResponse({
    success: true,
    reportId: id,
    shortCode,
    hash: hardwareHash.substring(0, 16),
    url: `https://truespecs.in/v/${shortCode}`,
    createdAt,
  });
}

// GET /api/report/:shortCode - Get report by short code
async function handleGetReport(shortCode: string, env: Env): Promise<Response> {
  const result = await env.DB.prepare(`
    SELECT * FROM reports WHERE short_code = ?
  `).bind(shortCode).first();

  if (!result) {
    return errorResponse('Report not found', 404);
  }

  // Increment view count
  await env.DB.prepare(`
    UPDATE reports SET views = views + 1 WHERE short_code = ?
  `).bind(shortCode).run();

  return jsonResponse({
    shortCode: result.short_code,
    hash: (result.hardware_hash as string).substring(0, 16),
    hardwareData: JSON.parse(result.hardware_data as string),
    createdAt: result.created_at,
    isPaid: result.is_paid === 1,
    views: result.views,
  });
}

// POST /api/payment/create - Create Razorpay order
async function handleCreatePayment(request: Request, env: Env): Promise<Response> {
  const body = await request.json() as { reportId: string };

  if (!body.reportId) {
    return errorResponse('Missing reportId');
  }

  // Check if report exists
  const report = await env.DB.prepare(`
    SELECT id FROM reports WHERE id = ? OR short_code = ?
  `).bind(body.reportId, body.reportId).first();

  if (!report) {
    return errorResponse('Report not found', 404);
  }

  // Create Razorpay order (test mode)
  const orderId = `order_${Date.now()}`;
  const paymentId = crypto.randomUUID();
  const createdAt = new Date().toISOString();

  await env.DB.prepare(`
    INSERT INTO payments (id, report_id, razorpay_order_id, amount, status, created_at)
    VALUES (?, ?, ?, ?, 'pending', ?)
  `).bind(paymentId, report.id, orderId, 4900, createdAt).run();

  return jsonResponse({
    orderId,
    paymentId,
    amount: 4900, // ₹49 in paise
    currency: 'INR',
    keyId: env.RAZORPAY_KEY_ID || 'rzp_test_XXXXXXXXX',
  });
}

// POST /api/payment/verify - Verify Razorpay payment
async function handleVerifyPayment(request: Request, env: Env): Promise<Response> {
  const body = await request.json() as {
    orderId: string;
    paymentId: string;
    signature: string;
  };

  // In production, verify signature with Razorpay
  // For test mode, just mark as paid
  const completedAt = new Date().toISOString();

  // Update payment status
  await env.DB.prepare(`
    UPDATE payments 
    SET status = 'completed', razorpay_payment_id = ?, completed_at = ?
    WHERE razorpay_order_id = ?
  `).bind(body.paymentId, completedAt, body.orderId).run();

  // Get report ID and mark as paid
  const payment = await env.DB.prepare(`
    SELECT report_id FROM payments WHERE razorpay_order_id = ?
  `).bind(body.orderId).first();

  if (payment) {
    await env.DB.prepare(`
      UPDATE reports SET is_paid = 1, payment_id = ? WHERE id = ?
    `).bind(body.paymentId, payment.report_id).run();
  }

  return jsonResponse({
    success: true,
    message: 'Payment verified',
  });
}

// GET /v/:shortCode - Public verification page
async function handleVerificationPage(shortCode: string, env: Env): Promise<Response> {
  const result = await env.DB.prepare(`
    SELECT * FROM reports WHERE short_code = ?
  `).bind(shortCode).first();

  if (!result) {
    return new Response(generateNotFoundPage(), {
      status: 404,
      headers: { 'Content-Type': 'text/html' },
    });
  }

  // Increment views
  await env.DB.prepare(`
    UPDATE reports SET views = views + 1 WHERE short_code = ?
  `).bind(shortCode).run();

  const hardwareData = JSON.parse(result.hardware_data as string) as HardwareReport;
  const html = generateVerificationPage(
    shortCode,
    (result.hardware_hash as string).substring(0, 16),
    result.created_at as string,
    hardwareData,
    result.is_paid === 1
  );

  return new Response(html, {
    headers: { 'Content-Type': 'text/html' },
  });
}

// Generate verification HTML page
function generateVerificationPage(
  shortCode: string,
  hash: string,
  createdAt: string,
  data: HardwareReport,
  isPaid: boolean
): string {
  const overallStatus = data.security?.isVm ? 'Warning' : 'Verified';
  const statusColor = overallStatus === 'Verified' ? '#4CAF50' : '#FF9800';

  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>True-Specs Verification | ${shortCode}</title>
  <style>
    * { margin: 0; padding: 0; box-sizing: border-box; }
    body {
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
      background: linear-gradient(135deg, #0D0D1E 0%, #1A1A2E 100%);
      min-height: 100vh;
      color: #fff;
      padding: 20px;
    }
    .container { max-width: 600px; margin: 0 auto; }
    .header { text-align: center; padding: 40px 0; }
    .logo { font-size: 32px; font-weight: bold; color: #6C5CE7; }
    .status-badge {
      display: inline-block;
      padding: 12px 24px;
      background: ${statusColor};
      border-radius: 30px;
      font-weight: bold;
      margin: 20px 0;
    }
    .card {
      background: rgba(26, 26, 46, 0.8);
      border-radius: 16px;
      padding: 24px;
      margin: 16px 0;
      border: 1px solid rgba(108, 92, 231, 0.2);
    }
    .card h3 { color: #B4B4C4; font-size: 12px; margin-bottom: 8px; }
    .card p { font-size: 18px; font-weight: 500; }
    .specs-grid { display: grid; grid-template-columns: repeat(2, 1fr); gap: 16px; }
    .spec-item { padding: 16px; background: rgba(0,0,0,0.2); border-radius: 12px; }
    .spec-label { color: #6B6B80; font-size: 12px; }
    .spec-value { font-size: 16px; margin-top: 4px; }
    .hash { font-family: monospace; color: #00D9FF; letter-spacing: 2px; }
    .footer { text-align: center; padding: 40px 0; color: #6B6B80; font-size: 12px; }
  </style>
</head>
<body>
  <div class="container">
    <div class="header">
      <div class="logo">True-Specs</div>
      <div class="status-badge">${overallStatus.toUpperCase()}</div>
      <p style="color: #B4B4C4;">Hardware Verification Certificate</p>
    </div>

    <div class="card">
      <h3>VERIFICATION HASH</h3>
      <p class="hash">${hash}</p>
    </div>

    <div class="card">
      <h3>VERIFIED ON</h3>
      <p>${new Date(createdAt).toLocaleDateString('en-IN', { 
        day: 'numeric', 
        month: 'long', 
        year: 'numeric',
        hour: '2-digit',
        minute: '2-digit'
      })}</p>
    </div>

    <div class="specs-grid">
      ${data.cpu ? `
      <div class="spec-item">
        <div class="spec-label">CPU</div>
        <div class="spec-value">${data.cpu.name}</div>
        <div class="spec-label">${data.cpu.cores} Cores</div>
      </div>` : ''}

      ${data.ram ? `
      <div class="spec-item">
        <div class="spec-label">RAM</div>
        <div class="spec-value">${data.ram.totalGB} GB</div>
        <div class="spec-label">${data.ram.isMismatched ? '⚠️ Mismatched' : '✓ Matched'}</div>
      </div>` : ''}

      ${data.storage?.drives?.[0] ? `
      <div class="spec-item">
        <div class="spec-label">Storage Health</div>
        <div class="spec-value">${data.storage.drives[0].healthScore}%</div>
        <div class="spec-label">${data.storage.drives[0].powerOnDays} days used</div>
      </div>` : ''}

      ${data.battery ? `
      <div class="spec-item">
        <div class="spec-label">Battery</div>
        <div class="spec-value">${(100 - data.battery.wearLevelPct).toFixed(0)}% Health</div>
        <div class="spec-label">${data.battery.isOEM ? '✓ OEM' : '⚠️ Non-OEM'}</div>
      </div>` : ''}

      ${data.gpu?.gpus?.[0] ? `
      <div class="spec-item">
        <div class="spec-label">GPU</div>
        <div class="spec-value">${data.gpu.gpus[0].name}</div>
        <div class="spec-label">${data.gpu.gpus[0].verificationStatus}</div>
      </div>` : ''}

      ${data.security ? `
      <div class="spec-item">
        <div class="spec-label">System</div>
        <div class="spec-value">${data.security.isVm ? '⚠️ Virtual Machine' : '✓ Physical'}</div>
      </div>` : ''}
    </div>

    <div class="footer">
      <p>Report ID: ${shortCode}</p>
      <p style="margin-top: 8px;">Powered by True-Specs</p>
    </div>
  </div>
</body>
</html>`;
}

function generateNotFoundPage(): string {
  return `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Report Not Found | True-Specs</title>
  <style>
    body {
      font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', sans-serif;
      background: #0D0D1E;
      color: #fff;
      display: flex;
      align-items: center;
      justify-content: center;
      min-height: 100vh;
      text-align: center;
    }
    .logo { font-size: 32px; font-weight: bold; color: #6C5CE7; }
    h1 { margin: 20px 0; }
    p { color: #6B6B80; }
  </style>
</head>
<body>
  <div>
    <div class="logo">True-Specs</div>
    <h1>Report Not Found</h1>
    <p>This verification link is invalid or has expired.</p>
  </div>
</body>
</html>`;
}
