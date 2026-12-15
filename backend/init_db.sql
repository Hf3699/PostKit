-- ============================================================
-- Social Marketing App — Supabase Database Schema
-- Run this in your Supabase SQL Editor (supabase.com > SQL Editor)
-- ============================================================

-- User profiles (extends Supabase auth.users)
CREATE TABLE IF NOT EXISTS profiles (
    id UUID REFERENCES auth.users ON DELETE CASCADE PRIMARY KEY,
    full_name TEXT,
    avatar_url TEXT,
    plan VARCHAR(20) DEFAULT 'free',          -- 'free' | 'pro'
    custom_daily_limit INT,                   -- NULL = use server default
    auto_reply_enabled BOOLEAN DEFAULT FALSE, -- Inbox AI auto-reply toggle
    onboarding_completed BOOLEAN DEFAULT FALSE,
    onboarding_skipped BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMPTZ DEFAULT NOW()
);

-- Auto-create profile on signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.profiles (id, full_name, avatar_url)
    VALUES (
        NEW.id,
        NEW.raw_user_meta_data->>'full_name',
        NEW.raw_user_meta_data->>'avatar_url'
    )
    ON CONFLICT (id) DO NOTHING;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- AI usage tracking (for secure daily quota enforcement)
CREATE TABLE IF NOT EXISTS ai_usage_log (
    id SERIAL PRIMARY KEY,
    user_id UUID REFERENCES auth.users ON DELETE CASCADE NOT NULL,
    action VARCHAR(40) NOT NULL, -- 'generate_draft' | 'revise_draft' | 'suggest_reply'
    created_at TIMESTAMPTZ DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_ai_usage_user_date ON ai_usage_log (user_id, created_at);

-- Brand settings (one per user)
CREATE TABLE IF NOT EXISTS brands (
    id SERIAL PRIMARY KEY,
    user_id UUID REFERENCES auth.users ON DELETE CASCADE NOT NULL UNIQUE,
    settings JSONB NOT NULL DEFAULT '{}',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);
ALTER TABLE user_templates ADD COLUMN IF NOT EXISTS design_data JSONB DEFAULT '{}';
ALTER TABLE user_templates ADD COLUMN IF NOT EXISTS preview_image TEXT;

-- Connected social accounts
CREATE TABLE IF NOT EXISTS social_accounts (
    id SERIAL PRIMARY KEY,
    user_id UUID REFERENCES auth.users ON DELETE CASCADE NOT NULL,
    platform VARCHAR(20) NOT NULL, -- 'facebook' | 'instagram' | 'tiktok' | 'twitter' | 'linkedin'
    account_name TEXT,
    platform_user_id TEXT,
    access_token TEXT,
    refresh_token TEXT,
    token_expires_at TIMESTAMPTZ,
    status VARCHAR(20) DEFAULT 'connected',
    connected_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE(user_id, platform, platform_user_id)
);
ALTER TABLE social_accounts ADD COLUMN IF NOT EXISTS metrics_access_token TEXT;

-- User templates (starter + custom)
CREATE TABLE IF NOT EXISTS user_templates (
    id SERIAL PRIMARY KEY,
    user_id UUID REFERENCES auth.users ON DELETE CASCADE NOT NULL,
    name VARCHAR(80) NOT NULL,
    base_layout VARCHAR(20) DEFAULT 'news', -- 'news' | 'center' | 'split' | 'overlay' | 'offer'
    background VARCHAR(7) DEFAULT '#17171C',
    foreground VARCHAR(7) DEFAULT '#F5F7FA',
    accent VARCHAR(7) DEFAULT '#1DD1A1',
    font VARCHAR(20) DEFAULT 'modern',
    created_at TIMESTAMPTZ DEFAULT NOW(),
    updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Posts (drafts, scheduled, published)
CREATE TABLE IF NOT EXISTS posts (
    id SERIAL PRIMARY KEY,
    user_id UUID REFERENCES auth.users ON DELETE CASCADE NOT NULL,
    brief TEXT,
    kind VARCHAR(20) DEFAULT 'image',
    template VARCHAR(20) DEFAULT 'news',
    title TEXT,
    description TEXT,
    caption TEXT,
    cta TEXT,
    image_url TEXT,
    asset_url TEXT,
    target_accounts JSONB DEFAULT '[]',
    platform_settings JSONB DEFAULT '{}',
    publish_results JSONB DEFAULT '[]',
    status VARCHAR(20) DEFAULT 'draft', -- 'draft' | 'scheduled' | 'published' | 'partial' | 'failed'
    scheduled_at TIMESTAMPTZ,
    published_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT NOW()
);
ALTER TABLE posts ADD COLUMN IF NOT EXISTS likes_by_platform JSONB DEFAULT '{}';
ALTER TABLE posts ADD COLUMN IF NOT EXISTS likes_errors JSONB DEFAULT '{}';
ALTER TABLE posts ADD COLUMN IF NOT EXISTS comments_count_by_platform JSONB DEFAULT '{}';
ALTER TABLE posts ADD COLUMN IF NOT EXISTS comments_errors JSONB DEFAULT '{}';
ALTER TABLE posts ADD COLUMN IF NOT EXISTS latest_comments_cache JSONB DEFAULT '[]';
ALTER TABLE posts ADD COLUMN IF NOT EXISTS image_base64 TEXT;

-- Publishing history log
CREATE TABLE IF NOT EXISTS publish_log (
    id SERIAL PRIMARY KEY,
    user_id UUID REFERENCES auth.users ON DELETE CASCADE NOT NULL,
    post_id INT REFERENCES posts ON DELETE SET NULL,
    platform VARCHAR(20) NOT NULL,
    account_name TEXT,
    caption TEXT,
    status VARCHAR(20) DEFAULT 'pending',
    external_post_id TEXT,
    error_message TEXT,
    published_at TIMESTAMPTZ DEFAULT NOW()
);

-- Inbox comments
CREATE TABLE IF NOT EXISTS inbox_comments (
    id SERIAL PRIMARY KEY,
    user_id UUID REFERENCES auth.users ON DELETE CASCADE NOT NULL,
    platform VARCHAR(20) NOT NULL,
    post_id INT REFERENCES posts ON DELETE SET NULL,
    external_comment_id TEXT,
    author_name TEXT,
    author_handle TEXT,
    message TEXT NOT NULL,
    suggested_reply TEXT,
    replied BOOLEAN DEFAULT FALSE,
    reply_text TEXT,
    unread BOOLEAN DEFAULT TRUE,
    received_at TIMESTAMPTZ DEFAULT NOW()
);

-- ============================================================
-- Row Level Security — users can only access their own data
-- ============================================================
ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE ai_usage_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE brands ENABLE ROW LEVEL SECURITY;
ALTER TABLE social_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE user_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE posts ENABLE ROW LEVEL SECURITY;
ALTER TABLE publish_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE inbox_comments ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Users view own profile" ON profiles FOR SELECT USING (auth.uid() = id);
CREATE POLICY "Users update own profile" ON profiles FOR UPDATE USING (auth.uid() = id);
CREATE POLICY "Users view own usage" ON ai_usage_log FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "Users manage own brand" ON brands FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own social accounts" ON social_accounts FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own templates" ON user_templates FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own posts" ON posts FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users view own publish log" ON publish_log FOR ALL USING (auth.uid() = user_id);
CREATE POLICY "Users manage own inbox" ON inbox_comments FOR ALL USING (auth.uid() = user_id);
