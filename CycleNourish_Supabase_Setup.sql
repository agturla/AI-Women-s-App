-- ============================================================
-- CycleNourish PH — Supabase Database Schema
-- Run this in: Supabase Dashboard → SQL Editor → New Query
-- ============================================================

-- ── 1. BETA USERS ──────────────────────────────────────────
-- One row per user. Saved at the end of onboarding.
CREATE TABLE IF NOT EXISTS beta_users (
  user_id        UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email          TEXT NOT NULL,
  name           TEXT NOT NULL,
  age            INT,
  region         TEXT,                          -- Philippine region
  last_period    DATE NOT NULL,                 -- Day 1 of most recent cycle
  cycle_length   INT DEFAULT 28,                -- avg cycle length in days
  period_days    INT DEFAULT 5,                 -- avg period duration
  goals          TEXT[] DEFAULT '{}',           -- health goals selected at onboarding
  top_symptoms   TEXT[] DEFAULT '{}',           -- worst symptoms (self-reported)
  dietary_prefs  TEXT[] DEFAULT '{}',           -- vegetarian, halal, etc.
  budget         TEXT,                          -- budget sensitivity
  food_culture   TEXT,                          -- Filipino / mixed / international
  consented_at   TIMESTAMPTZ NOT NULL,          -- when they ticked the consent box
  joined_at      TIMESTAMPTZ DEFAULT NOW(),
  updated_at     TIMESTAMPTZ DEFAULT NOW()
);

-- ── 2. DAILY LOGS ──────────────────────────────────────────
-- One row per user per day. This is the core data moat table.
CREATE TABLE IF NOT EXISTS daily_logs (
  log_id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID NOT NULL REFERENCES beta_users(user_id) ON DELETE CASCADE,
  log_date       DATE NOT NULL,                 -- YYYY-MM-DD, the day being logged
  cycle_day      INT,                           -- computed day within cycle (1–35)
  phase          TEXT,                          -- menstrual / follicular / ovulatory / luteal
  physical_syms  TEXT[] DEFAULT '{}',           -- cramps, bloating, fatigue, etc.
  mood_syms      TEXT[] DEFAULT '{}',           -- anxious, irritable, happy, etc.
  sleep          TEXT,                          -- poor / okay / good / great
  energy         INT CHECK (energy BETWEEN 1 AND 5),
  foods_text     TEXT,                          -- free-text food diary
  followed_rec   TEXT,                          -- did she follow yesterday's rec?
  notes          TEXT,                          -- free-text anything
  logged_at      TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE (user_id, log_date)                    -- one log per day per user
);

-- ── 3. CYCLES ──────────────────────────────────────────────
-- One row per detected cycle. Auto-created when a new period is logged.
CREATE TABLE IF NOT EXISTS cycles (
  cycle_id       UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID NOT NULL REFERENCES beta_users(user_id) ON DELETE CASCADE,
  cycle_number   INT NOT NULL,                  -- 1st, 2nd, 3rd cycle tracked
  period_start   DATE NOT NULL,                 -- Day 1
  period_end     DATE,                          -- null until period ends
  cycle_length   INT,                           -- null until next cycle starts
  status         TEXT DEFAULT 'active'          -- active / completed
);

-- ── 4. FEEDBACK ────────────────────────────────────────────
-- Captures food recommendation feedback for future ML training
CREATE TABLE IF NOT EXISTS recommendation_feedback (
  feedback_id    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID NOT NULL REFERENCES beta_users(user_id) ON DELETE CASCADE,
  log_date       DATE NOT NULL,
  foods_tried    TEXT[] DEFAULT '{}',           -- foods they actually tried from the rec
  helped_with    TEXT[] DEFAULT '{}',           -- which symptoms improved
  rating         INT CHECK (rating BETWEEN 1 AND 5),
  comment        TEXT,
  created_at     TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- ROW LEVEL SECURITY — users only see their own data
-- ============================================================

ALTER TABLE beta_users              ENABLE ROW LEVEL SECURITY;
ALTER TABLE daily_logs              ENABLE ROW LEVEL SECURITY;
ALTER TABLE cycles                  ENABLE ROW LEVEL SECURITY;
ALTER TABLE recommendation_feedback ENABLE ROW LEVEL SECURITY;

-- beta_users policies
CREATE POLICY "Users can view own profile"
  ON beta_users FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own profile"
  ON beta_users FOR INSERT WITH CHECK (auth.uid() = user_id);

CREATE POLICY "Users can update own profile"
  ON beta_users FOR UPDATE USING (auth.uid() = user_id);

-- daily_logs policies
CREATE POLICY "Users can view own logs"
  ON daily_logs FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own logs"
  ON daily_logs FOR INSERT WITH CHECK (auth.uid() = user_id);

-- cycles policies
CREATE POLICY "Users can view own cycles"
  ON cycles FOR SELECT USING (auth.uid() = user_id);

CREATE POLICY "Users can insert own cycles"
  ON cycles FOR INSERT WITH CHECK (auth.uid() = user_id);

-- recommendation_feedback policies
CREATE POLICY "Users can manage own feedback"
  ON recommendation_feedback FOR ALL USING (auth.uid() = user_id);

-- ============================================================
-- ANALYTICS VIEWS (for Alex — not exposed to app users)
-- ============================================================

-- How many users signed up, with cycle info
CREATE OR REPLACE VIEW v_beta_summary AS
SELECT
  COUNT(DISTINCT u.user_id)                         AS total_users,
  COUNT(DISTINCT l.user_id)                         AS users_who_logged,
  COUNT(l.log_id)                                   AS total_logs,
  ROUND(COUNT(l.log_id)::numeric / NULLIF(COUNT(DISTINCT l.user_id),0), 1) AS avg_logs_per_user,
  MODE() WITHIN GROUP (ORDER BY u.region)           AS top_region,
  MIN(u.joined_at)::date                            AS first_signup
FROM beta_users u
LEFT JOIN daily_logs l ON l.user_id = u.user_id;

-- Most commonly logged symptoms across all users
CREATE OR REPLACE VIEW v_top_symptoms AS
SELECT
  UNNEST(physical_syms || mood_syms) AS symptom,
  COUNT(*) AS frequency,
  ROUND(AVG(energy),2) AS avg_energy_when_symptom
FROM daily_logs
GROUP BY symptom
ORDER BY frequency DESC;

-- 7-day and 30-day retention
CREATE OR REPLACE VIEW v_retention AS
SELECT
  u.user_id,
  u.name,
  u.joined_at::date AS join_date,
  COUNT(l.log_id) AS total_logs,
  MAX(l.log_date) AS last_log_date,
  (CURRENT_DATE - u.joined_at::date) AS days_since_join,
  ROUND(COUNT(l.log_id)::numeric / NULLIF((CURRENT_DATE - u.joined_at::date + 1), 0) * 100, 1) AS completion_pct
FROM beta_users u
LEFT JOIN daily_logs l ON l.user_id = u.user_id
GROUP BY u.user_id, u.name, u.joined_at;

-- ============================================================
-- USEFUL QUERIES FOR ALEX (run in SQL Editor anytime)
-- ============================================================

-- See all users + their log count:
-- SELECT name, region, joined_at::date, total_logs, completion_pct FROM v_retention ORDER BY total_logs DESC;

-- See top symptoms:
-- SELECT * FROM v_top_symptoms LIMIT 20;

-- See any user's recent logs (replace the email):
-- SELECT l.log_date, l.phase, l.physical_syms, l.mood_syms, l.energy, l.foods_text
-- FROM daily_logs l JOIN beta_users u ON u.user_id = l.user_id
-- WHERE u.email = 'participant@gmail.com'
-- ORDER BY l.log_date DESC LIMIT 30;

-- Export everything for analysis (CSV download from Supabase Table Editor):
-- SELECT u.name, u.region, u.age, l.log_date, l.cycle_day, l.phase,
--        l.physical_syms, l.mood_syms, l.energy, l.sleep, l.foods_text
-- FROM daily_logs l JOIN beta_users u ON u.user_id = l.user_id
-- ORDER BY l.logged_at;
