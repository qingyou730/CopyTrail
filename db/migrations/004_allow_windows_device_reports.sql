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
