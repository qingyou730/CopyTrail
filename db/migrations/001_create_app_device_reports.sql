create extension if not exists pgcrypto with schema extensions;

create table if not exists public.app_device_reports (
    id uuid primary key default gen_random_uuid(),
    app_name text not null default 'CopyTrail',
    app_version text,
    build_number text,
    install_id uuid not null,
    platform text not null default 'macOS',
    os_version text,
    device_model text,
    architecture text,
    locale text,
    preferred_language text,
    timezone text,
    screen_width integer check (screen_width is null or screen_width between 0 and 20000),
    screen_height integer check (screen_height is null or screen_height between 0 and 20000),
    screen_scale numeric(4, 2) check (screen_scale is null or screen_scale between 0 and 10),
    app_theme text,
    app_language text,
    is_first_launch boolean,
    metadata jsonb not null default '{}'::jsonb,
    created_at timestamptz not null default now()
);

comment on table public.app_device_reports is 'Anonymous CopyTrail device check-ins. Does not store clipboard content.';
comment on column public.app_device_reports.install_id is 'Anonymous UUID generated locally by the app. Not a login identity.';
comment on column public.app_device_reports.metadata is 'Optional non-sensitive JSON for future app/device fields.';

create index if not exists app_device_reports_install_id_idx
    on public.app_device_reports (install_id);

create index if not exists app_device_reports_created_at_idx
    on public.app_device_reports (created_at desc);

create index if not exists app_device_reports_app_version_idx
    on public.app_device_reports (app_version);

alter table public.app_device_reports enable row level security;

revoke all on table public.app_device_reports from anon, authenticated;

grant insert (
    app_name,
    app_version,
    build_number,
    install_id,
    platform,
    os_version,
    device_model,
    architecture,
    locale,
    preferred_language,
    timezone,
    screen_width,
    screen_height,
    screen_scale,
    app_theme,
    app_language,
    is_first_launch,
    metadata
) on public.app_device_reports to anon, authenticated;

drop policy if exists "allow_device_report_inserts" on public.app_device_reports;

create policy "allow_device_report_inserts"
    on public.app_device_reports
    for insert
    to anon, authenticated
    with check (
        app_name = 'CopyTrail'
        and platform in ('macOS', 'Windows')
        and jsonb_typeof(metadata) = 'object'
    );
