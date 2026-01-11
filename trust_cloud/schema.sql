-- True-Specs Database Schema
-- Run with: wrangler d1 execute true-specs-db --file=schema.sql

-- Reports table - stores hardware audit reports
CREATE TABLE IF NOT EXISTS reports (
    id TEXT PRIMARY KEY,
    short_code TEXT UNIQUE NOT NULL,
    hardware_hash TEXT NOT NULL,
    hardware_data TEXT NOT NULL, -- JSON blob
    signature TEXT NOT NULL, -- ED25519 signature for verification
    created_at TEXT NOT NULL,
    device_id TEXT,
    is_paid INTEGER DEFAULT 0,
    payment_id TEXT,
    views INTEGER DEFAULT 0
);

-- Index for fast short code lookups
CREATE INDEX IF NOT EXISTS idx_short_code ON reports(short_code);

-- Index for device history
CREATE INDEX IF NOT EXISTS idx_device_id ON reports(device_id);

-- Payments table - tracks Razorpay payments
CREATE TABLE IF NOT EXISTS payments (
    id TEXT PRIMARY KEY,
    report_id TEXT NOT NULL,
    razorpay_order_id TEXT,
    razorpay_payment_id TEXT,
    amount INTEGER NOT NULL, -- in paise (4900 = ₹49)
    status TEXT DEFAULT 'pending', -- pending, completed, failed
    created_at TEXT NOT NULL,
    completed_at TEXT,
    FOREIGN KEY (report_id) REFERENCES reports(id)
);

CREATE INDEX IF NOT EXISTS idx_payment_report ON payments(report_id);
