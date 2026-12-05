-- ============================================================================
-- SAFAR MULTI-TENANT MIGRATION 1/4: CORE SCHEMA, ENUMS, TABLES, INDEXES, VIEWS
-- File: supabase/migrations/20261205120000_safar_core_schema.sql
-- ============================================================================
-- Tujuan:
-- 1. Mendefinisikan tipe ENUM resmi SAFAR (termasuk user_role 3-role dan travel_verification_status).
-- 2. Membangun seluruh tabel inti multi-tenant: profiles, travels, packages, schedules,
--    jamaah, documents, payments, installment_terms, notifications, ml_models,
--    ml_model_evaluations, dan ml_predictions.
-- 3. Menjamin kompatibilitas aditif (IF NOT EXISTS / ADD COLUMN IF NOT EXISTS).
-- 4. Menyediakan view agregasi v_jamaah_billing_summary dan v_installment_terms_summary
--    dengan security_invoker = true dan tanpa akses anon.
-- ============================================================================

-- 1. EXTENSIONS
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- 2. ENUMS
DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'user_role') THEN
        CREATE TYPE public.user_role AS ENUM ('platform_admin', 'travel', 'jamaah');
    END IF;
END $$;

ALTER TYPE public.user_role ADD VALUE IF NOT EXISTS 'platform_admin';
ALTER TYPE public.user_role ADD VALUE IF NOT EXISTS 'travel';

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'travel_verification_status') THEN
        CREATE TYPE public.travel_verification_status AS ENUM (
            'draft',
            'pending',
            'verified',
            'rejected',
            'suspended'
        );
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'jamaah_status') THEN
        CREATE TYPE public.jamaah_status AS ENUM (
            'Pendaftaran',
            'Dokumen Diproses',
            'Perlu Perbaikan',
            'Dokumen Terverifikasi',
            'Belum Lunas',
            'Siap Berangkat',
            'Sudah Berangkat',
            'Selesai'
        );
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'document_type') THEN
        CREATE TYPE public.document_type AS ENUM (
            'ktp',
            'kk',
            'passport',
            'foto',
            'buku-nikah',
            'kesehatan'
        );
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'document_status') THEN
        CREATE TYPE public.document_status AS ENUM (
            'Belum Ada',
            'Menunggu Verifikasi',
            'Lengkap',
            'Ditolak'
        );
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'payment_type') THEN
        CREATE TYPE public.payment_type AS ENUM ('full', 'installment');
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'payment_method') THEN
        CREATE TYPE public.payment_method AS ENUM ('transfer', 'cash');
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'payment_status') THEN
        CREATE TYPE public.payment_status AS ENUM ('pending', 'verified', 'rejected');
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'ml_model_status') THEN
        CREATE TYPE public.ml_model_status AS ENUM ('ready', 'active', 'archived', 'not_ready');
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'ml_risk_level') THEN
        CREATE TYPE public.ml_risk_level AS ENUM ('LOW', 'MEDIUM', 'HIGH');
    END IF;
END $$;

-- 3. TABEL UTAMA

-- 3.1 PROFILES (Ekstensi auth.users)
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name VARCHAR(150) NOT NULL,
    role public.user_role NOT NULL DEFAULT 'jamaah',
    phone VARCHAR(20),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3.2 TRAVELS (Entitas Tenant Biro Perjalanan)
CREATE TABLE IF NOT EXISTS public.travels (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    owner_profile_id UUID NOT NULL UNIQUE REFERENCES public.profiles(id) ON DELETE RESTRICT,
    name VARCHAR(150) NOT NULL,
    slug VARCHAR(160) UNIQUE,
    ppiu_number VARCHAR(100),
    pihk_number VARCHAR(100),
    description TEXT,
    address TEXT,
    phone VARCHAR(20),
    email VARCHAR(150),
    logo_path TEXT,
    legal_doc_path TEXT,
    verification_status public.travel_verification_status NOT NULL DEFAULT 'draft',
    rejection_reason TEXT,
    verified_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_travels_owner_profile_id ON public.travels(owner_profile_id);
CREATE INDEX IF NOT EXISTS idx_travels_verification_status ON public.travels(verification_status);

-- 3.3 PACKAGES (Paket Perjalanan Haji & Umrah Milik Travel)
CREATE TABLE IF NOT EXISTS public.packages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    travel_id UUID NOT NULL REFERENCES public.travels(id) ON DELETE RESTRICT,
    name VARCHAR(150) NOT NULL,
    type VARCHAR(50) NOT NULL DEFAULT 'Umrah Reguler',
    price NUMERIC(15, 2) NOT NULL CHECK (price >= 0),
    departure_date DATE NOT NULL,
    return_date DATE NOT NULL,
    duration INT NOT NULL CHECK (duration > 0),
    quota INT CHECK (quota IS NULL OR quota > 0),
    description TEXT,
    is_published BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.packages
    ADD COLUMN IF NOT EXISTS travel_id UUID REFERENCES public.travels(id) ON DELETE RESTRICT,
    ADD COLUMN IF NOT EXISTS is_published BOOLEAN NOT NULL DEFAULT FALSE;

DO $$
DECLARE
    v_null_count BIGINT;
BEGIN
    SELECT COUNT(*) INTO v_null_count FROM public.packages WHERE travel_id IS NULL;
    IF v_null_count > 0 THEN
        RAISE EXCEPTION 'Migrasi gagal: Ditemukan % paket dengan travel_id NULL. Lakukan backfill travel_id sebelum menerapkan NOT NULL.', v_null_count;
    END IF;
    ALTER TABLE public.packages ALTER COLUMN travel_id SET NOT NULL;
END $$;

CREATE INDEX IF NOT EXISTS idx_packages_travel_id ON public.packages(travel_id);
CREATE INDEX IF NOT EXISTS idx_packages_is_published ON public.packages(is_published);

-- 3.4 SCHEDULES (Jadwal & Agenda Perjalanan Paket)
CREATE TABLE IF NOT EXISTS public.schedules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    package_id UUID NOT NULL REFERENCES public.packages(id) ON DELETE CASCADE,
    date DATE NOT NULL,
    time TIME NOT NULL,
    activity VARCHAR(150) NOT NULL,
    location VARCHAR(150) NOT NULL,
    description TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_schedules_package_id ON public.schedules(package_id);

-- 3.5 JAMAAH (Data Administratif & Kepesertaan Paket Jamaah)
CREATE TABLE IF NOT EXISTS public.jamaah (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    profile_id UUID UNIQUE REFERENCES public.profiles(id) ON DELETE SET NULL,
    travel_id UUID REFERENCES public.travels(id) ON DELETE RESTRICT,
    nik VARCHAR(20) NOT NULL UNIQUE,
    passport_number VARCHAR(25),
    birth_date DATE NOT NULL,
    gender VARCHAR(10) NOT NULL CHECK (gender IN ('Laki-laki', 'Perempuan')),
    address TEXT NOT NULL,
    phone VARCHAR(20) NOT NULL,
    package_id UUID REFERENCES public.packages(id) ON DELETE SET NULL,
    status public.jamaah_status NOT NULL DEFAULT 'Pendaftaran',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.jamaah
    ADD COLUMN IF NOT EXISTS travel_id UUID REFERENCES public.travels(id) ON DELETE RESTRICT;

CREATE INDEX IF NOT EXISTS idx_jamaah_profile_id ON public.jamaah(profile_id);
CREATE INDEX IF NOT EXISTS idx_jamaah_travel_id ON public.jamaah(travel_id);
CREATE INDEX IF NOT EXISTS idx_jamaah_package_id ON public.jamaah(package_id);

-- 3.6 DOCUMENTS (Berkas Persyaratan Jamaah)
CREATE TABLE IF NOT EXISTS public.documents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    jamaah_id UUID NOT NULL REFERENCES public.jamaah(id) ON DELETE CASCADE,
    document_type public.document_type NOT NULL,
    file_path TEXT,
    status public.document_status NOT NULL DEFAULT 'Belum Ada',
    notes TEXT,
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_jamaah_doc_type UNIQUE (jamaah_id, document_type)
);

CREATE INDEX IF NOT EXISTS idx_documents_jamaah_id ON public.documents(jamaah_id);

-- 3.7 INSTALLMENT_TERMS (Jadwal Termin Cicilan Jamaah)
CREATE TABLE IF NOT EXISTS public.installment_terms (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    jamaah_id UUID NOT NULL REFERENCES public.jamaah(id) ON DELETE CASCADE,
    term_number INT NOT NULL CHECK (term_number > 0),
    title VARCHAR(100) NOT NULL,
    amount NUMERIC(15, 2) NOT NULL CHECK (amount > 0),
    due_date DATE NOT NULL,
    notes TEXT,
    created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_jamaah_term_number UNIQUE (jamaah_id, term_number)
);

CREATE INDEX IF NOT EXISTS idx_installment_terms_jamaah_id ON public.installment_terms(jamaah_id);
CREATE INDEX IF NOT EXISTS idx_installment_terms_due_date ON public.installment_terms(due_date);

-- 3.8 PAYMENTS (Transaksi Pembayaran Penuh & Cicilan)
CREATE TABLE IF NOT EXISTS public.payments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    jamaah_id UUID NOT NULL REFERENCES public.jamaah(id) ON DELETE CASCADE,
    installment_term_id UUID REFERENCES public.installment_terms(id) ON DELETE RESTRICT,
    amount NUMERIC(15, 2) NOT NULL CHECK (amount > 0),
    payment_type public.payment_type NOT NULL,
    payment_method public.payment_method NOT NULL,
    payment_date DATE NOT NULL DEFAULT CURRENT_DATE,
    bank_name VARCHAR(50),
    reference_number VARCHAR(100),
    proof_file_path TEXT,
    status public.payment_status NOT NULL DEFAULT 'pending',
    rejection_reason TEXT,
    admin_notes TEXT,
    verified_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_payments_jamaah_id ON public.payments(jamaah_id);
CREATE INDEX IF NOT EXISTS idx_payments_installment_term_id ON public.payments(installment_term_id);

-- 3.9 NOTIFICATIONS (Notifikasi In-App Persisten)
CREATE TABLE IF NOT EXISTS public.notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    profile_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    jamaah_id UUID REFERENCES public.jamaah(id) ON DELETE CASCADE,
    type VARCHAR(50) NOT NULL CHECK (
        type IN (
            'payment_verified',
            'payment_rejected',
            'payment_submitted',
            'payment_cash',
            'due_h7',
            'due_h1',
            'overdue',
            'document_submitted',
            'document_verified',
            'document_rejected',
            'admin_new_payment',
            'admin_new_document',
            'general'
        )
    ),
    title VARCHAR(200) NOT NULL,
    message TEXT NOT NULL,
    related_payment_id UUID REFERENCES public.payments(id) ON DELETE SET NULL,
    related_term_id UUID REFERENCES public.installment_terms(id) ON DELETE SET NULL,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    read_at TIMESTAMPTZ,
    dedup_key VARCHAR(150) UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_notifications_profile_unread ON public.notifications(profile_id, is_read, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_created_at ON public.notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_related_payment ON public.notifications(related_payment_id);
CREATE INDEX IF NOT EXISTS idx_notifications_related_term ON public.notifications(related_term_id);

-- 3.10 MACHINE LEARNING TABLES
CREATE TABLE IF NOT EXISTS public.ml_models (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    version VARCHAR(50) NOT NULL UNIQUE,
    algorithm VARCHAR(100) NOT NULL DEFAULT 'LogisticRegression',
    status public.ml_model_status NOT NULL DEFAULT 'ready',
    feature_names TEXT[] NOT NULL,
    weights JSONB NOT NULL,
    hyperparameters JSONB NOT NULL DEFAULT '{}'::jsonb,
    metrics JSONB NOT NULL DEFAULT '{}'::jsonb,
    notes TEXT,
    created_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ml_models_status ON public.ml_models(status);
CREATE INDEX IF NOT EXISTS idx_ml_models_version ON public.ml_models(version);

CREATE TABLE IF NOT EXISTS public.ml_model_evaluations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    model_id UUID NOT NULL REFERENCES public.ml_models(id) ON DELETE CASCADE,
    evaluation_date DATE NOT NULL DEFAULT CURRENT_DATE,
    sample_count INT NOT NULL CHECK (sample_count >= 0),
    class_0_count INT NOT NULL DEFAULT 0 CHECK (class_0_count >= 0),
    class_1_count INT NOT NULL DEFAULT 0 CHECK (class_1_count >= 0),
    precision_score NUMERIC(5, 4),
    recall_score NUMERIC(5, 4),
    f1_score NUMERIC(5, 4),
    pr_auc NUMERIC(5, 4),
    confusion_matrix JSONB NOT NULL DEFAULT '{"tp": 0, "fp": 0, "tn": 0, "fn": 0}'::jsonb,
    notes TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ml_evaluations_model_id ON public.ml_model_evaluations(model_id);

CREATE TABLE IF NOT EXISTS public.ml_predictions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    model_id UUID REFERENCES public.ml_models(id) ON DELETE SET NULL,
    term_id UUID NOT NULL REFERENCES public.installment_terms(id) ON DELETE CASCADE,
    jamaah_id UUID NOT NULL REFERENCES public.jamaah(id) ON DELETE CASCADE,
    risk_score NUMERIC(5, 4) NOT NULL CHECK (risk_score >= 0.0 AND risk_score <= 1.0),
    risk_level public.ml_risk_level NOT NULL,
    model_version VARCHAR(50) NOT NULL,
    feature_snapshot JSONB NOT NULL DEFAULT '{}'::jsonb,
    predicted_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_term_model_prediction UNIQUE (term_id, model_version)
);

CREATE INDEX IF NOT EXISTS idx_ml_predictions_term_id ON public.ml_predictions(term_id);
CREATE INDEX IF NOT EXISTS idx_ml_predictions_jamaah_id ON public.ml_predictions(jamaah_id);
CREATE INDEX IF NOT EXISTS idx_ml_predictions_risk_level ON public.ml_predictions(risk_level);

-- 4. VIEWS AGREGASI (SECURITY INVOKER = TRUE, TANPA AKSES ANON)
CREATE OR REPLACE VIEW public.v_jamaah_billing_summary
WITH (security_invoker = true)
AS
WITH payment_summary AS (
    SELECT
        jamaah_id,
        COALESCE(SUM(amount) FILTER (WHERE status = 'verified'), 0) AS total_terbayar,
        COALESCE(SUM(amount) FILTER (WHERE status = 'pending'), 0) AS pending_verifikasi
    FROM public.payments
    GROUP BY jamaah_id
),
document_summary AS (
    SELECT
        jamaah_id,
        COUNT(*) FILTER (WHERE status = 'Lengkap') AS dokumen_lengkap,
        COUNT(*) FILTER (WHERE status = 'Menunggu Verifikasi') AS dokumen_menunggu,
        COUNT(*) FILTER (WHERE status = 'Ditolak') AS dokumen_ditolak
    FROM public.documents
    GROUP BY jamaah_id
)
SELECT
    j.id AS jamaah_id,
    j.profile_id,
    j.travel_id,
    p.full_name,
    j.nik,
    j.phone,
    pkg.id AS package_id,
    pkg.name AS package_name,
    COALESCE(pkg.price, 0) AS package_price,
    COALESCE(ps.total_terbayar, 0) AS total_terbayar,
    COALESCE(ps.pending_verifikasi, 0) AS pending_verifikasi,
    GREATEST(0, COALESCE(pkg.price, 0) - COALESCE(ps.total_terbayar, 0)) AS sisa_tagihan,
    CASE
        WHEN COALESCE(ps.total_terbayar, 0) = 0 THEN 'Belum Bayar'
        WHEN COALESCE(ps.total_terbayar, 0) >= COALESCE(pkg.price, 0) THEN 'Lunas'
        ELSE 'Cicilan'
    END AS status_pelunasan,
    LEAST(
        100,
        ROUND(COALESCE(ds.dokumen_lengkap, 0)::numeric / 6.0 * 100)
    ) AS persentase_dokumen,
    COALESCE(ds.dokumen_lengkap, 0) AS dokumen_lengkap,
    COALESCE(ds.dokumen_menunggu, 0) AS dokumen_menunggu,
    COALESCE(ds.dokumen_ditolak, 0) AS dokumen_ditolak,
    j.status AS status_jamaah,
    CASE
        WHEN COALESCE(ds.dokumen_ditolak, 0) > 0 THEN 'Perlu Perbaikan'
        WHEN COALESCE(ds.dokumen_lengkap, 0) >= 6 THEN 'Dokumen Terverifikasi'
        WHEN COALESCE(ds.dokumen_menunggu, 0) > 0 OR COALESCE(ds.dokumen_lengkap, 0) > 0 THEN 'Dokumen Diproses'
        ELSE 'Pendaftaran'
    END AS status_dokumen
FROM public.jamaah j
LEFT JOIN public.profiles p ON j.profile_id = p.id
LEFT JOIN public.packages pkg ON j.package_id = pkg.id
LEFT JOIN payment_summary ps ON j.id = ps.jamaah_id
LEFT JOIN document_summary ds ON j.id = ds.jamaah_id;

REVOKE ALL ON public.v_jamaah_billing_summary FROM PUBLIC, anon;
GRANT SELECT ON public.v_jamaah_billing_summary TO authenticated;

CREATE OR REPLACE VIEW public.v_installment_terms_summary
WITH (security_invoker = true)
AS
WITH term_payment_stats AS (
    SELECT
        installment_term_id,
        COALESCE(SUM(amount) FILTER (WHERE status = 'verified'), 0) AS total_verified,
        COALESCE(SUM(amount) FILTER (WHERE status = 'pending'), 0) AS total_pending
    FROM public.payments
    WHERE installment_term_id IS NOT NULL
    GROUP BY installment_term_id
)
SELECT
    t.id AS term_id,
    t.id,
    t.jamaah_id,
    t.term_number,
    t.title,
    t.amount AS target_amount,
    t.amount,
    t.due_date,
    t.notes,
    t.created_by,
    t.created_at,
    t.updated_at,
    COALESCE(s.total_verified, 0) AS verified_amount,
    COALESCE(s.total_pending, 0) AS pending_amount,
    GREATEST(0, t.amount - COALESCE(s.total_verified, 0)) AS remaining_amount,
    CASE
        WHEN COALESCE(s.total_verified, 0) >= t.amount THEN 'paid'
        WHEN COALESCE(s.total_verified, 0) < t.amount AND COALESCE(s.total_pending, 0) > 0 THEN 'pending'
        WHEN COALESCE(s.total_verified, 0) < t.amount
             AND (CURRENT_TIMESTAMP AT TIME ZONE 'Asia/Jakarta')::DATE > t.due_date THEN 'overdue'
        ELSE 'unpaid'
    END AS status
FROM public.installment_terms t
LEFT JOIN term_payment_stats s ON t.id = s.installment_term_id;

REVOKE ALL ON public.v_installment_terms_summary FROM PUBLIC, anon;
GRANT SELECT ON public.v_installment_terms_summary TO authenticated;
