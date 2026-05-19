alter table public.app_device_reports
    alter column app_name set default 'CopyTrail';

comment on table public.app_device_reports is 'Anonymous CopyTrail device check-ins. Does not store clipboard content.';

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
