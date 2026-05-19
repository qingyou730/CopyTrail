using System.IO;
using System.Net.Http;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using System.Threading;
using System.Windows;
using System.Windows.Markup;

namespace CopyTrail.Windows.Services;

public sealed class DeviceReporter
{
    public static DeviceReporter Shared { get; } = new();

    private const string SupabaseProjectUrl = "https://rahlmpqpcsyqeslxbgmw.supabase.co";
    private const string SupabasePublishableKey = "sb_publishable_t6ywRG1YLK9T_FkUpSA8EA_BDNNpoRy";
    private static readonly HttpClient Http = new();
    private readonly string _statePath = Path.Combine(AppSettings.AppDataDirectory, "telemetry.json");

    private DeviceReporter() { }

    public void ReportIfNeeded(string reason, AppSettings settings)
    {
        if (string.IsNullOrWhiteSpace(SupabasePublishableKey))
        {
            return;
        }

        var state = LoadState();
        var snapshot = DeviceSnapshot.Create(reason, settings, state.InstallId, state.LastReportAt is null);
        var shouldReport = state.LastReportAt is null
            || state.LastFingerprint != snapshot.Fingerprint
            || DateTimeOffset.Now - state.LastReportAt.Value >= TimeSpan.FromHours(24);

        if (!shouldReport)
        {
            return;
        }

        _ = Task.Run(async () =>
        {
            if (await SendAsync(snapshot.Payload))
            {
                state.LastReportAt = DateTimeOffset.Now;
                state.LastFingerprint = snapshot.Fingerprint;
                SaveState(state);
            }
        });
    }

    private async Task<bool> SendAsync(DeviceReportPayload payload)
    {
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Post, $"{SupabaseProjectUrl}/rest/v1/app_device_reports");
            request.Headers.Add("apikey", SupabasePublishableKey);
            request.Headers.Add("Authorization", $"Bearer {SupabasePublishableKey}");
            request.Headers.Add("Prefer", "return=minimal");
            request.Content = new StringContent(
                JsonSerializer.Serialize(payload, new JsonSerializerOptions
                {
                    DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull
                }),
                Encoding.UTF8,
                "application/json");

            using var response = await Http.SendAsync(request);
            return response.IsSuccessStatusCode;
        }
        catch
        {
            return false;
        }
    }

    private TelemetryState LoadState()
    {
        try
        {
            if (File.Exists(_statePath))
            {
                var state = JsonSerializer.Deserialize<TelemetryState>(File.ReadAllText(_statePath));
                if (state is not null)
                {
                    return state;
                }
            }
        }
        catch
        {
            // Use a fresh anonymous install ID if the state file is corrupt.
        }

        return new TelemetryState();
    }

    private void SaveState(TelemetryState state)
    {
        Directory.CreateDirectory(AppSettings.AppDataDirectory);
        File.WriteAllText(_statePath, JsonSerializer.Serialize(state, new JsonSerializerOptions { WriteIndented = true }));
    }

    private sealed class TelemetryState
    {
        public Guid InstallId { get; set; } = Guid.NewGuid();
        public DateTimeOffset? LastReportAt { get; set; }
        public string? LastFingerprint { get; set; }
    }
}

internal sealed class DeviceSnapshot
{
    public required DeviceReportPayload Payload { get; init; }
    public required string Fingerprint { get; init; }

    public static DeviceSnapshot Create(string reason, AppSettings settings, Guid installId, bool isFirstLaunch)
    {
        var assembly = Assembly.GetExecutingAssembly().GetName();
        var appVersion = assembly.Version?.ToString(3);
        var osVersion = Environment.OSVersion.VersionString;
        var architecture = RuntimeInformation.ProcessArchitecture.ToString().ToLowerInvariant();
        var locale = XmlLanguage.GetLanguage(Thread.CurrentThread.CurrentCulture.IetfLanguageTag).IetfLanguageTag;
        var preferredLanguage = Thread.CurrentThread.CurrentUICulture.IetfLanguageTag;
        var timezone = TimeZoneInfo.Local.Id;
        var deviceModel = Environment.MachineName;

        var payload = new DeviceReportPayload
        {
            AppName = "CopyTrail",
            AppVersion = appVersion,
            BuildNumber = assembly.Version?.Revision.ToString(),
            InstallId = installId,
            Platform = "Windows",
            OsVersion = osVersion,
            DeviceModel = deviceModel,
            Architecture = architecture,
            Locale = locale,
            PreferredLanguage = preferredLanguage,
            Timezone = timezone,
            ScreenWidth = (int)SystemParameters.PrimaryScreenWidth,
            ScreenHeight = (int)SystemParameters.PrimaryScreenHeight,
            ScreenScale = 1.0,
            AppTheme = settings.Theme.ToString().ToLowerInvariant(),
            AppLanguage = settings.Language == AppLanguage.Zh ? "zh" : "en",
            IsFirstLaunch = isFirstLaunch,
            Metadata = new Dictionary<string, string>
            {
                ["reason"] = reason,
                ["machine_name_hash"] = Convert.ToHexString(System.Security.Cryptography.SHA256.HashData(Encoding.UTF8.GetBytes(Environment.MachineName)))[..16]
            }
        };

        return new DeviceSnapshot
        {
            Payload = payload,
            Fingerprint = string.Join("|",
                appVersion,
                osVersion,
                deviceModel,
                architecture,
                locale,
                preferredLanguage,
                timezone,
                settings.Theme,
                settings.Language)
        };
    }
}

internal sealed class DeviceReportPayload
{
    [JsonPropertyName("app_name")]
    public string AppName { get; set; } = "CopyTrail";

    [JsonPropertyName("app_version")]
    public string? AppVersion { get; set; }

    [JsonPropertyName("build_number")]
    public string? BuildNumber { get; set; }

    [JsonPropertyName("install_id")]
    public Guid InstallId { get; set; }

    [JsonPropertyName("platform")]
    public string Platform { get; set; } = "Windows";

    [JsonPropertyName("os_version")]
    public string? OsVersion { get; set; }

    [JsonPropertyName("device_model")]
    public string? DeviceModel { get; set; }

    [JsonPropertyName("architecture")]
    public string? Architecture { get; set; }

    [JsonPropertyName("locale")]
    public string? Locale { get; set; }

    [JsonPropertyName("preferred_language")]
    public string? PreferredLanguage { get; set; }

    [JsonPropertyName("timezone")]
    public string? Timezone { get; set; }

    [JsonPropertyName("screen_width")]
    public int? ScreenWidth { get; set; }

    [JsonPropertyName("screen_height")]
    public int? ScreenHeight { get; set; }

    [JsonPropertyName("screen_scale")]
    public double? ScreenScale { get; set; }

    [JsonPropertyName("app_theme")]
    public string? AppTheme { get; set; }

    [JsonPropertyName("app_language")]
    public string? AppLanguage { get; set; }

    [JsonPropertyName("is_first_launch")]
    public bool? IsFirstLaunch { get; set; }

    [JsonPropertyName("metadata")]
    public Dictionary<string, string> Metadata { get; set; } = [];
}
