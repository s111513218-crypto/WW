-- 好室友：共居生活協作系統資料庫
-- PostgreSQL 15+
CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE households (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  invite_code text UNIQUE,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  display_name text NOT NULL,
  line_user_id text,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (household_id, display_name),
  UNIQUE (line_user_id)
);

CREATE TABLE chores (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  title text NOT NULL,
  description text,
  icon text NOT NULL DEFAULT '✨',
  points integer NOT NULL DEFAULT 10 CHECK (points >= 0),
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE tasks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  chore_id uuid REFERENCES chores(id) ON DELETE SET NULL,
  title text NOT NULL,
  assignee_id uuid REFERENCES members(id) ON DELETE SET NULL,
  due_date date NOT NULL DEFAULT CURRENT_DATE,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','completed','cancelled')),
  points_awarded integer NOT NULL DEFAULT 0 CHECK (points_awarded >= 0),
  completed_at timestamptz,
  proof_url text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((status = 'completed') = (completed_at IS NOT NULL))
);

CREATE TABLE inventory_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  name text NOT NULL,
  icon text NOT NULL DEFAULT '📦',
  quantity numeric(10,2) NOT NULL DEFAULT 0 CHECK (quantity >= 0),
  unit text NOT NULL DEFAULT '個',
  threshold numeric(10,2) NOT NULL DEFAULT 1 CHECK (threshold >= 0),
  updated_by uuid REFERENCES members(id) ON DELETE SET NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (household_id, name)
);

CREATE TABLE point_ledger (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  household_id uuid NOT NULL REFERENCES households(id) ON DELETE CASCADE,
  member_id uuid NOT NULL REFERENCES members(id) ON DELETE CASCADE,
  task_id uuid REFERENCES tasks(id) ON DELETE SET NULL,
  points integer NOT NULL,
  reason text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX tasks_household_due_idx ON tasks (household_id, due_date, status);
CREATE INDEX tasks_assignee_idx ON tasks (assignee_id, due_date);
CREATE INDEX inventory_household_idx ON inventory_items (household_id, name);
CREATE INDEX point_ledger_member_idx ON point_ledger (member_id, created_at DESC);

-- 分數以 point_ledger 加總，保留每一筆加分紀錄，避免覆寫歷史。
CREATE VIEW member_point_totals AS
SELECT m.id AS member_id, m.household_id, m.display_name,
       COALESCE(SUM(pl.points), 0)::bigint AS total_points
FROM members m
LEFT JOIN point_ledger pl ON pl.member_id = m.id
GROUP BY m.id, m.household_id, m.display_name;

-- 正式部署時，請依使用的登入方式設定 household/member 權限政策，
-- 並將照片放在私有物件儲存區，避免公開暴露住戶資料。
