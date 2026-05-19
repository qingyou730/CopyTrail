#define WIN32_LEAN_AND_MEAN
#define NOMINMAX

#include <windows.h>
#include <windowsx.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <commctrl.h>
#include <gdiplus.h>
#include <winhttp.h>
#include <objbase.h>
#include <algorithm>
#include <cstdint>
#include <fstream>
#include <map>
#include <sstream>
#include <string>
#include <thread>
#include <vector>

#include "../resources/resource.h"

using namespace Gdiplus;

constexpr int WM_TRAY = WM_APP + 100;
constexpr int APP_WIDTH = 392;
constexpr int APP_HEIGHT = 612;
constexpr int MAX_HISTORY = 1000;
constexpr size_t MAX_CLIP_BYTES = 20 * 1024 * 1024;
constexpr wchar_t APP_VERSION[] = L"1.0.0";
constexpr wchar_t SUPABASE_URL[] = L"https://rahlmpqpcsyqeslxbgmw.supabase.co";
constexpr wchar_t SUPABASE_KEY[] = L"sb_publishable_t6ywRG1YLK9T_FkUpSA8EA_BDNNpoRy";

enum class ClipKind : uint32_t { Text = 0, Image = 1, Files = 2, RichText = 3, Html = 4, Other = 5 };
enum class ThemeMode { Light, Dark };
enum class AppLanguage { Zh, En };

struct ClipboardEntry {
    uint64_t id = 0;
    uint64_t fileTime = 0;
    bool pinned = false;
    ClipKind kind = ClipKind::Other;
    uint32_t format = 0;
    uint64_t hash = 0;
    std::wstring formatName;
    std::wstring preview;
    std::vector<uint8_t> data;
};

struct Settings {
    ThemeMode theme = ThemeMode::Light;
    AppLanguage language = AppLanguage::Zh;
    std::wstring installId;
    uint64_t lastReportAt = 0;
    std::wstring lastFingerprint;
};

struct Palette {
    Color bg;
    Color surface;
    Color row;
    Color text;
    Color muted;
    Color border;
    Color accent;
    Color accentSoft;
    Color danger;
};

struct Action {
    RECT rc{};
    int type = 0;
    size_t index = 0;
    std::wstring value;
};

HINSTANCE g_inst = nullptr;
HWND g_hidden = nullptr;
HWND g_popup = nullptr;
HWND g_search = nullptr;
NOTIFYICONDATAW g_nid{};
ULONG_PTR g_gdiplusToken = 0;
Settings g_settings;
std::vector<ClipboardEntry> g_entries;
std::vector<Action> g_actions;
std::wstring g_query;
std::wstring g_filter = L"all";
int g_scroll = 0;
bool g_restoring = false;
uint64_t g_nextId = 1;
HBRUSH g_editBrush = nullptr;

enum ActionType {
    ActRow = 1,
    ActPin = 2,
    ActDelete = 3,
    ActFilter = 4,
    ActTheme = 5,
    ActLanguage = 6,
    ActGroup = 7,
    ActReward = 8,
    ActClose = 9
};

std::wstring Widen(const std::string& s) {
    if (s.empty()) return L"";
    int len = MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
    std::wstring out(len, L'\0');
    MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), out.data(), len);
    return out;
}

std::string Narrow(const std::wstring& s) {
    if (s.empty()) return "";
    int len = WideCharToMultiByte(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0, nullptr, nullptr);
    std::string out(len, '\0');
    WideCharToMultiByte(CP_UTF8, 0, s.data(), (int)s.size(), out.data(), len, nullptr, nullptr);
    return out;
}

std::wstring AppDataDir() {
    PWSTR path = nullptr;
    std::wstring dir;
    if (SUCCEEDED(SHGetKnownFolderPath(FOLDERID_RoamingAppData, 0, nullptr, &path))) {
        dir = path;
        CoTaskMemFree(path);
    } else {
        wchar_t fallback[MAX_PATH]{};
        GetEnvironmentVariableW(L"APPDATA", fallback, MAX_PATH);
        dir = fallback;
    }
    dir += L"\\CopyTrail";
    CreateDirectoryW(dir.c_str(), nullptr);
    return dir;
}

std::wstring ExeDir() {
    wchar_t path[MAX_PATH]{};
    GetModuleFileNameW(nullptr, path, MAX_PATH);
    PathRemoveFileSpecW(path);
    return path;
}

std::wstring JoinPath(const std::wstring& a, const std::wstring& b) {
    if (a.empty()) return b;
    if (a.back() == L'\\') return a + b;
    return a + L"\\" + b;
}

uint64_t NowFileTime() {
    FILETIME ft{};
    GetSystemTimeAsFileTime(&ft);
    return (uint64_t(ft.dwHighDateTime) << 32) | ft.dwLowDateTime;
}

uint64_t Fnv1a(const uint8_t* data, size_t size, uint64_t seed = 1469598103934665603ull) {
    uint64_t hash = seed;
    for (size_t i = 0; i < size; ++i) {
        hash ^= data[i];
        hash *= 1099511628211ull;
    }
    return hash;
}

uint64_t HashEntry(ClipKind kind, uint32_t format, const std::wstring& formatName, const std::vector<uint8_t>& data) {
    uint64_t h = Fnv1a(reinterpret_cast<const uint8_t*>(&kind), sizeof(kind));
    h = Fnv1a(reinterpret_cast<const uint8_t*>(&format), sizeof(format), h);
    h = Fnv1a(reinterpret_cast<const uint8_t*>(formatName.data()), formatName.size() * sizeof(wchar_t), h);
    h = Fnv1a(data.data(), data.size(), h);
    return h;
}

std::wstring Tr(const wchar_t* zh, const wchar_t* en) {
    return g_settings.language == AppLanguage::Zh ? zh : en;
}

Palette Colors() {
    if (g_settings.theme == ThemeMode::Dark) {
        return {
            Color(255, 17, 19, 24),
            Color(255, 26, 29, 36),
            Color(255, 32, 36, 44),
            Color(255, 244, 246, 250),
            Color(255, 155, 163, 176),
            Color(255, 58, 64, 76),
            Color(255, 73, 145, 255),
            Color(255, 42, 62, 92),
            Color(255, 255, 105, 105)
        };
    }
    return {
        Color(255, 246, 247, 249),
        Color(255, 255, 255, 255),
        Color(255, 255, 255, 255),
        Color(255, 23, 26, 33),
        Color(255, 105, 112, 124),
        Color(255, 225, 229, 235),
        Color(255, 42, 126, 246),
        Color(255, 232, 241, 255),
        Color(255, 218, 72, 72)
    };
}

void AddRoundedRect(GraphicsPath& path, RectF r, float radius) {
    float d = radius * 2.0f;
    path.AddArc(r.X, r.Y, d, d, 180, 90);
    path.AddArc(r.X + r.Width - d, r.Y, d, d, 270, 90);
    path.AddArc(r.X + r.Width - d, r.Y + r.Height - d, d, d, 0, 90);
    path.AddArc(r.X, r.Y + r.Height - d, d, d, 90, 90);
    path.CloseFigure();
}

void FillRound(Graphics& g, RectF r, float radius, Color fill, Color stroke = Color(0, 0, 0, 0)) {
    GraphicsPath path;
    AddRoundedRect(path, r, radius);
    SolidBrush brush(fill);
    g.FillPath(&brush, &path);
    if (stroke.GetAlpha() > 0) {
        Pen pen(stroke, 1.0f);
        g.DrawPath(&pen, &path);
    }
}

void DrawStringFit(Graphics& g, const std::wstring& text, const Font& font, RectF rect, Color color, StringAlignment align = StringAlignmentNear) {
    SolidBrush brush(color);
    StringFormat fmt;
    fmt.SetTrimming(StringTrimmingEllipsisCharacter);
    fmt.SetFormatFlags(StringFormatFlagsNoWrap);
    fmt.SetAlignment(align);
    fmt.SetLineAlignment(StringAlignmentCenter);
    g.DrawString(text.c_str(), -1, &font, rect, &fmt, &brush);
}

std::wstring KindLabel(ClipKind kind) {
    switch (kind) {
        case ClipKind::Text: return Tr(L"文本", L"Text");
        case ClipKind::Image: return Tr(L"图片", L"Image");
        case ClipKind::Files: return Tr(L"文件", L"Files");
        case ClipKind::RichText: return Tr(L"富文本", L"RTF");
        case ClipKind::Html: return Tr(L"网页", L"HTML");
        default: return Tr(L"其他", L"Other");
    }
}

std::wstring TimeLabel(uint64_t value) {
    FILETIME ft{ DWORD(value & 0xffffffff), DWORD(value >> 32) };
    FILETIME local{};
    SYSTEMTIME st{};
    FileTimeToLocalFileTime(&ft, &local);
    FileTimeToSystemTime(&local, &st);
    wchar_t buf[32]{};
    swprintf(buf, 32, L"%02d:%02d", st.wHour, st.wMinute);
    return buf;
}

void WriteU32(std::ofstream& out, uint32_t v) { out.write(reinterpret_cast<const char*>(&v), sizeof(v)); }
void WriteU64(std::ofstream& out, uint64_t v) { out.write(reinterpret_cast<const char*>(&v), sizeof(v)); }
void WriteBool(std::ofstream& out, bool v) { uint8_t b = v ? 1 : 0; out.write(reinterpret_cast<const char*>(&b), sizeof(b)); }

void WriteWString(std::ofstream& out, const std::wstring& s) {
    WriteU32(out, (uint32_t)s.size());
    if (!s.empty()) out.write(reinterpret_cast<const char*>(s.data()), s.size() * sizeof(wchar_t));
}

bool ReadU32(std::ifstream& in, uint32_t& v) { return bool(in.read(reinterpret_cast<char*>(&v), sizeof(v))); }
bool ReadU64(std::ifstream& in, uint64_t& v) { return bool(in.read(reinterpret_cast<char*>(&v), sizeof(v))); }
bool ReadBool(std::ifstream& in, bool& v) { uint8_t b = 0; if (!in.read(reinterpret_cast<char*>(&b), 1)) return false; v = b != 0; return true; }

bool ReadWString(std::ifstream& in, std::wstring& s) {
    uint32_t len = 0;
    if (!ReadU32(in, len) || len > 1024 * 1024) return false;
    s.assign(len, L'\0');
    if (len == 0) return true;
    return bool(in.read(reinterpret_cast<char*>(s.data()), len * sizeof(wchar_t)));
}

std::wstring HistoryPath() { return JoinPath(AppDataDir(), L"history.bin"); }
std::wstring SettingsPath() { return JoinPath(AppDataDir(), L"settings.ini"); }

void SaveHistory() {
    auto path = HistoryPath();
    std::ofstream out(path.c_str(), std::ios::binary | std::ios::trunc);
    if (!out) return;
    const char magic[] = "CTRAIL2";
    out.write(magic, 7);
    WriteU32(out, (uint32_t)g_entries.size());
    for (const auto& e : g_entries) {
        WriteU64(out, e.id);
        WriteU64(out, e.fileTime);
        WriteBool(out, e.pinned);
        WriteU32(out, (uint32_t)e.kind);
        WriteU32(out, e.format);
        WriteU64(out, e.hash);
        WriteWString(out, e.formatName);
        WriteWString(out, e.preview);
        WriteU32(out, (uint32_t)e.data.size());
        if (!e.data.empty()) out.write(reinterpret_cast<const char*>(e.data.data()), e.data.size());
    }
}

void LoadHistory() {
    auto path = HistoryPath();
    std::ifstream in(path.c_str(), std::ios::binary);
    if (!in) return;
    char magic[8]{};
    in.read(magic, 7);
    if (std::string(magic, 7) != "CTRAIL2") return;
    uint32_t count = 0;
    if (!ReadU32(in, count) || count > 5000) return;
    g_entries.clear();
    for (uint32_t i = 0; i < count; ++i) {
        ClipboardEntry e;
        uint32_t kind = 0;
        uint32_t dataLen = 0;
        if (!ReadU64(in, e.id) || !ReadU64(in, e.fileTime) || !ReadBool(in, e.pinned) ||
            !ReadU32(in, kind) || !ReadU32(in, e.format) || !ReadU64(in, e.hash) ||
            !ReadWString(in, e.formatName) || !ReadWString(in, e.preview) || !ReadU32(in, dataLen)) {
            return;
        }
        if (dataLen > MAX_CLIP_BYTES) return;
        e.kind = (ClipKind)kind;
        e.data.resize(dataLen);
        if (dataLen && !in.read(reinterpret_cast<char*>(e.data.data()), dataLen)) return;
        g_nextId = std::max(g_nextId, e.id + 1);
        g_entries.push_back(std::move(e));
    }
}

std::map<std::wstring, std::wstring> ReadSettingsMap() {
    std::map<std::wstring, std::wstring> map;
    auto path = SettingsPath();
    std::ifstream in(path.c_str());
    std::string line;
    while (std::getline(in, line)) {
        auto pos = line.find('=');
        if (pos == std::string::npos) continue;
        map[Widen(line.substr(0, pos))] = Widen(line.substr(pos + 1));
    }
    return map;
}

void SaveSettings() {
    auto path = SettingsPath();
    std::ofstream out(path.c_str(), std::ios::trunc);
    out << "theme=" << (g_settings.theme == ThemeMode::Dark ? "dark" : "light") << "\n";
    out << "language=" << (g_settings.language == AppLanguage::Zh ? "zh" : "en") << "\n";
    out << "install_id=" << Narrow(g_settings.installId) << "\n";
    out << "last_report_at=" << g_settings.lastReportAt << "\n";
    out << "last_fingerprint=" << Narrow(g_settings.lastFingerprint) << "\n";
}

std::wstring NewGuidString() {
    GUID guid{};
    CoCreateGuid(&guid);
    wchar_t buf[64]{};
    StringFromGUID2(guid, buf, 64);
    std::wstring s = buf;
    if (!s.empty() && s.front() == L'{') s = s.substr(1, s.size() - 2);
    std::transform(s.begin(), s.end(), s.begin(), towlower);
    return s;
}

void LoadSettings() {
    auto m = ReadSettingsMap();
    g_settings.theme = m[L"theme"] == L"dark" ? ThemeMode::Dark : ThemeMode::Light;
    g_settings.language = m[L"language"] == L"en" ? AppLanguage::En : AppLanguage::Zh;
    g_settings.installId = m[L"install_id"].empty() ? NewGuidString() : m[L"install_id"];
    if (!m[L"last_report_at"].empty()) g_settings.lastReportAt = std::wcstoull(m[L"last_report_at"].c_str(), nullptr, 10);
    g_settings.lastFingerprint = m[L"last_fingerprint"];
    SaveSettings();
}

std::wstring ClipboardFormatName(UINT fmt) {
    wchar_t name[256]{};
    if (GetClipboardFormatNameW(fmt, name, 256)) return name;
    return L"";
}

std::vector<uint8_t> CopyGlobalData(UINT fmt) {
    std::vector<uint8_t> data;
    HANDLE h = GetClipboardData(fmt);
    if (!h) return data;
    SIZE_T size = GlobalSize(h);
    if (size == 0 || size > MAX_CLIP_BYTES) return data;
    void* p = GlobalLock(h);
    if (!p) return data;
    data.assign(static_cast<uint8_t*>(p), static_cast<uint8_t*>(p) + size);
    GlobalUnlock(h);
    return data;
}

std::wstring StringFromUtf16Bytes(const std::vector<uint8_t>& data) {
    size_t chars = data.size() / sizeof(wchar_t);
    const wchar_t* raw = reinterpret_cast<const wchar_t*>(data.data());
    size_t len = 0;
    while (len < chars && raw[len] != 0) ++len;
    return std::wstring(raw, raw + len);
}

std::wstring TrimPreview(std::wstring text, size_t maxLen = 160) {
    for (auto& c : text) {
        if (c == L'\r' || c == L'\n' || c == L'\t') c = L' ';
    }
    while (text.find(L"  ") != std::wstring::npos) {
        text.replace(text.find(L"  "), 2, L" ");
    }
    if (text.size() > maxLen) text = text.substr(0, maxLen) + L"...";
    return text.empty() ? L" " : text;
}

std::wstring FilePreviewFromDrop(const std::vector<uint8_t>& data) {
    HGLOBAL h = GlobalAlloc(GMEM_MOVEABLE, data.size());
    if (!h) return Tr(L"文件", L"Files");
    void* p = GlobalLock(h);
    memcpy(p, data.data(), data.size());
    GlobalUnlock(h);
    HDROP drop = (HDROP)h;
    UINT count = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
    std::wstring preview = count == 1 ? Tr(L"1 个文件", L"1 file") : std::to_wstring(count) + Tr(L" 个文件", L" files");
    if (count > 0) {
        wchar_t path[MAX_PATH]{};
        DragQueryFileW(drop, 0, path, MAX_PATH);
        preview += L" · ";
        preview += PathFindFileNameW(path);
    }
    GlobalFree(h);
    return preview;
}

bool EntryMatches(const ClipboardEntry& e) {
    if (g_filter == L"pinned" && !e.pinned) return false;
    if (g_filter == L"text" && e.kind != ClipKind::Text) return false;
    if (g_filter == L"image" && e.kind != ClipKind::Image) return false;
    if (g_filter == L"files" && e.kind != ClipKind::Files) return false;
    if (g_filter == L"rtf" && e.kind != ClipKind::RichText) return false;
    if (g_filter == L"html" && e.kind != ClipKind::Html) return false;
    if (g_filter == L"other" && e.kind != ClipKind::Other) return false;
    if (!g_query.empty()) {
        std::wstring hay = e.preview + L" " + KindLabel(e.kind);
        std::wstring q = g_query;
        std::transform(hay.begin(), hay.end(), hay.begin(), towlower);
        std::transform(q.begin(), q.end(), q.begin(), towlower);
        if (hay.find(q) == std::wstring::npos) return false;
    }
    return true;
}

std::vector<size_t> FilteredIndices() {
    std::vector<size_t> indices;
    for (size_t i = 0; i < g_entries.size(); ++i) {
        if (EntryMatches(g_entries[i])) indices.push_back(i);
    }
    std::stable_sort(indices.begin(), indices.end(), [](size_t a, size_t b) {
        const auto& x = g_entries[a];
        const auto& y = g_entries[b];
        if (x.pinned != y.pinned) return x.pinned > y.pinned;
        return x.fileTime > y.fileTime;
    });
    return indices;
}

void TrimHistory() {
    while (g_entries.size() > MAX_HISTORY) {
        auto it = std::min_element(g_entries.begin(), g_entries.end(), [](const auto& a, const auto& b) {
            if (a.pinned != b.pinned) return !a.pinned && b.pinned;
            return a.fileTime < b.fileTime;
        });
        if (it == g_entries.end()) break;
        g_entries.erase(it);
    }
}

void AddHistoryEntry(ClipboardEntry entry) {
    entry.id = g_nextId++;
    entry.fileTime = NowFileTime();
    entry.hash = HashEntry(entry.kind, entry.format, entry.formatName, entry.data);
    for (auto& existing : g_entries) {
        if (existing.hash == entry.hash) {
            existing.fileTime = entry.fileTime;
            if (g_popup) InvalidateRect(g_popup, nullptr, TRUE);
            SaveHistory();
            return;
        }
    }
    g_entries.push_back(std::move(entry));
    TrimHistory();
    SaveHistory();
    if (g_popup) InvalidateRect(g_popup, nullptr, TRUE);
}

bool TryCaptureFormat(UINT fmt, ClipKind kind, ClipboardEntry& out) {
    auto data = CopyGlobalData(fmt);
    if (data.empty()) return false;
    out.kind = kind;
    out.format = fmt;
    out.formatName = ClipboardFormatName(fmt);
    out.data = std::move(data);
    if (kind == ClipKind::Text) {
        out.preview = TrimPreview(StringFromUtf16Bytes(out.data));
    } else if (kind == ClipKind::Files) {
        out.preview = FilePreviewFromDrop(out.data);
    } else if (kind == ClipKind::Image) {
        out.preview = Tr(L"图片内容", L"Image content");
    } else if (kind == ClipKind::Html) {
        out.preview = Tr(L"网页片段", L"HTML fragment");
    } else if (kind == ClipKind::RichText) {
        out.preview = Tr(L"富文本内容", L"Rich text content");
    } else {
        out.preview = out.formatName.empty() ? Tr(L"剪贴板内容", L"Clipboard content") : out.formatName;
    }
    return true;
}

void CaptureClipboard() {
    if (g_restoring) {
        g_restoring = false;
        return;
    }
    if (!OpenClipboard(g_hidden)) return;
    ClipboardEntry entry;
    UINT html = RegisterClipboardFormatW(L"HTML Format");
    UINT rtf = RegisterClipboardFormatW(L"Rich Text Format");
    bool ok = false;
    if (IsClipboardFormatAvailable(CF_HDROP)) ok = TryCaptureFormat(CF_HDROP, ClipKind::Files, entry);
    if (!ok && IsClipboardFormatAvailable(CF_DIBV5)) ok = TryCaptureFormat(CF_DIBV5, ClipKind::Image, entry);
    if (!ok && IsClipboardFormatAvailable(CF_DIB)) ok = TryCaptureFormat(CF_DIB, ClipKind::Image, entry);
    if (!ok && IsClipboardFormatAvailable(html)) ok = TryCaptureFormat(html, ClipKind::Html, entry);
    if (!ok && IsClipboardFormatAvailable(rtf)) ok = TryCaptureFormat(rtf, ClipKind::RichText, entry);
    if (!ok && IsClipboardFormatAvailable(CF_UNICODETEXT)) ok = TryCaptureFormat(CF_UNICODETEXT, ClipKind::Text, entry);
    if (!ok) {
        UINT fmt = 0;
        while ((fmt = EnumClipboardFormats(fmt)) != 0) {
            if (fmt == CF_BITMAP || fmt == CF_ENHMETAFILE || fmt == CF_METAFILEPICT || fmt == CF_OWNERDISPLAY) continue;
            if (TryCaptureFormat(fmt, ClipKind::Other, entry)) {
                ok = true;
                break;
            }
        }
    }
    CloseClipboard();
    if (ok) AddHistoryEntry(std::move(entry));
}

void RestoreEntry(const ClipboardEntry& e) {
    UINT fmt = e.format;
    if (!e.formatName.empty() && fmt >= 0xC000) {
        fmt = RegisterClipboardFormatW(e.formatName.c_str());
    }
    if (!fmt || e.data.empty()) return;
    if (!OpenClipboard(g_hidden)) return;
    EmptyClipboard();
    HGLOBAL h = GlobalAlloc(GMEM_MOVEABLE, e.data.size());
    if (!h) {
        CloseClipboard();
        return;
    }
    void* p = GlobalLock(h);
    memcpy(p, e.data.data(), e.data.size());
    GlobalUnlock(h);
    if (!SetClipboardData(fmt, h)) GlobalFree(h);
    g_restoring = true;
    CloseClipboard();
}

std::string JsonEscape(const std::wstring& input) {
    std::string s = Narrow(input);
    std::string out;
    for (unsigned char c : s) {
        switch (c) {
            case '\\': out += "\\\\"; break;
            case '"': out += "\\\""; break;
            case '\n': out += "\\n"; break;
            case '\r': out += "\\r"; break;
            case '\t': out += "\\t"; break;
            default:
                if (c < 0x20) {
                    char buf[8]{};
                    snprintf(buf, sizeof(buf), "\\u%04x", c);
                    out += buf;
                } else {
                    out.push_back((char)c);
                }
        }
    }
    return out;
}

std::wstring ComputerName() {
    wchar_t name[256]{};
    DWORD size = 256;
    GetComputerNameW(name, &size);
    return name;
}

std::wstring LocaleName() {
    wchar_t locale[LOCALE_NAME_MAX_LENGTH]{};
    GetUserDefaultLocaleName(locale, LOCALE_NAME_MAX_LENGTH);
    return locale;
}

std::wstring TimezoneName() {
    TIME_ZONE_INFORMATION tzi{};
    GetTimeZoneInformation(&tzi);
    return tzi.StandardName[0] ? tzi.StandardName : L"";
}

std::wstring ArchitectureName() {
#if defined(_M_X64) || defined(__x86_64__)
    return L"x64";
#elif defined(_M_ARM64) || defined(__aarch64__)
    return L"arm64";
#else
    return L"x86";
#endif
}

std::wstring SnapshotFingerprint() {
    std::wstringstream ss;
    ss << APP_VERSION << L"|Windows|" << ArchitectureName() << L"|"
       << LocaleName() << L"|" << TimezoneName() << L"|"
       << (g_settings.theme == ThemeMode::Dark ? L"dark" : L"light") << L"|"
       << (g_settings.language == AppLanguage::Zh ? L"zh" : L"en");
    return ss.str();
}

void SendDeviceReport(const std::wstring& reason) {
    uint64_t now = NowFileTime();
    std::wstring fingerprint = SnapshotFingerprint();
    const uint64_t day = 24ull * 60 * 60 * 10000000ull;
    if (g_settings.lastReportAt && g_settings.lastFingerprint == fingerprint && now - g_settings.lastReportAt < day) return;

    std::wstring host = L"rahlmpqpcsyqeslxbgmw.supabase.co";
    std::string body = "{";
    body += "\"app_name\":\"CopyTrail\",";
    body += "\"app_version\":\"1.0.0\",";
    body += "\"build_number\":\"1\",";
    body += "\"install_id\":\"" + JsonEscape(g_settings.installId) + "\",";
    body += "\"platform\":\"Windows\",";
    body += "\"os_version\":\"Windows\",";
    body += "\"device_model\":\"" + JsonEscape(ComputerName()) + "\",";
    body += "\"architecture\":\"" + JsonEscape(ArchitectureName()) + "\",";
    body += "\"locale\":\"" + JsonEscape(LocaleName()) + "\",";
    body += "\"preferred_language\":\"" + JsonEscape(LocaleName()) + "\",";
    body += "\"timezone\":\"" + JsonEscape(TimezoneName()) + "\",";
    body += "\"screen_width\":" + std::to_string(GetSystemMetrics(SM_CXSCREEN)) + ",";
    body += "\"screen_height\":" + std::to_string(GetSystemMetrics(SM_CYSCREEN)) + ",";
    body += "\"screen_scale\":1.0,";
    body += "\"app_theme\":\"" + std::string(g_settings.theme == ThemeMode::Dark ? "dark" : "light") + "\",";
    body += "\"app_language\":\"" + std::string(g_settings.language == AppLanguage::Zh ? "zh" : "en") + "\",";
    body += "\"is_first_launch\":" + std::string(g_settings.lastReportAt == 0 ? "true" : "false") + ",";
    body += "\"metadata\":{\"reason\":\"" + JsonEscape(reason) + "\",\"runtime\":\"native-win32\"}";
    body += "}";

    HINTERNET session = WinHttpOpen(L"CopyTrail/1.0", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY, WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
    if (!session) return;
    HINTERNET connect = WinHttpConnect(session, host.c_str(), INTERNET_DEFAULT_HTTPS_PORT, 0);
    if (!connect) {
        WinHttpCloseHandle(session);
        return;
    }
    HINTERNET request = WinHttpOpenRequest(connect, L"POST", L"/rest/v1/app_device_reports", nullptr, WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, WINHTTP_FLAG_SECURE);
    if (!request) {
        WinHttpCloseHandle(connect);
        WinHttpCloseHandle(session);
        return;
    }
    std::wstring key = SUPABASE_KEY;
    std::wstring headers = L"apikey: " + key + L"\r\nAuthorization: Bearer " + key + L"\r\nContent-Type: application/json\r\nPrefer: return=minimal\r\n";
    BOOL sent = WinHttpSendRequest(request, headers.c_str(), (DWORD)headers.size(), (LPVOID)body.data(), (DWORD)body.size(), (DWORD)body.size(), 0);
    BOOL received = sent && WinHttpReceiveResponse(request, nullptr);
    DWORD status = 0;
    DWORD statusSize = sizeof(status);
    if (received) {
        WinHttpQueryHeaders(request, WINHTTP_QUERY_STATUS_CODE | WINHTTP_QUERY_FLAG_NUMBER, nullptr, &status, &statusSize, nullptr);
    }
    WinHttpCloseHandle(request);
    WinHttpCloseHandle(connect);
    WinHttpCloseHandle(session);
    if (status >= 200 && status < 300) {
        g_settings.lastReportAt = now;
        g_settings.lastFingerprint = fingerprint;
        SaveSettings();
    }
}

void ReportAsync(const std::wstring& reason) {
    std::thread([reason]() { SendDeviceReport(reason); }).detach();
}

void AddAction(int type, RECT rc, size_t index = 0, std::wstring value = L"") {
    g_actions.push_back({ rc, type, index, std::move(value) });
}

bool InRect(const RECT& r, int x, int y) {
    return x >= r.left && x <= r.right && y >= r.top && y <= r.bottom;
}

void DrawChip(Graphics& g, const Font& font, const std::wstring& label, const std::wstring& value, int x, int y, int w) {
    auto p = Colors();
    bool active = g_filter == value;
    RectF r((REAL)x, (REAL)y, (REAL)w, 28.0f);
    FillRound(g, r, 12.0f, active ? p.accent : p.surface, active ? p.accent : p.border);
    DrawStringFit(g, label, font, r, active ? Color(255, 255, 255, 255) : p.muted, StringAlignmentCenter);
    RECT hr{ x, y, x + w, y + 28 };
    AddAction(ActFilter, hr, 0, value);
}

void DrawButton(Graphics& g, const Font& font, const std::wstring& label, int x, int y, int w, int type) {
    auto p = Colors();
    RectF r((REAL)x, (REAL)y, (REAL)w, 36.0f);
    FillRound(g, r, 10.0f, p.surface, p.border);
    DrawStringFit(g, label, font, r, p.text, StringAlignmentCenter);
    RECT hr{ x, y, x + w, y + 36 };
    AddAction(type, hr);
}

void PaintPopup(HWND hwnd) {
    PAINTSTRUCT ps{};
    HDC hdc = BeginPaint(hwnd, &ps);
    Graphics g(hdc);
    g.SetSmoothingMode(SmoothingModeAntiAlias);
    auto p = Colors();
    SolidBrush bg(p.bg);
    g.FillRectangle(&bg, 0, 0, APP_WIDTH, APP_HEIGHT);
    g_actions.clear();

    FontFamily family(L"Segoe UI");
    Font title(&family, 22, FontStyleBold, UnitPixel);
    Font subtitle(&family, 12, FontStyleRegular, UnitPixel);
    Font body(&family, 13, FontStyleRegular, UnitPixel);
    Font small(&family, 11, FontStyleRegular, UnitPixel);
    Font chip(&family, 12, FontStyleRegular, UnitPixel);
    Font rowTitle(&family, 14, FontStyleBold, UnitPixel);

    DrawStringFit(g, L"CopyTrail", title, RectF(16, 12, 190, 30), p.text);
    std::wstring sub = std::to_wstring(g_entries.size()) + Tr(L" 条记录 · 本地保存", L" items · local only");
    DrawStringFit(g, sub, subtitle, RectF(18, 42, 220, 20), p.muted);
    DrawButton(g, small, g_settings.theme == ThemeMode::Dark ? L"☀" : L"◐", 276, 16, 34, ActTheme);
    DrawButton(g, small, g_settings.language == AppLanguage::Zh ? L"EN" : L"中", 318, 16, 34, ActLanguage);
    DrawButton(g, small, L"×", 360, 16, 22, ActClose);

    DrawChip(g, chip, Tr(L"全部", L"All"), L"all", 16, 116, 46);
    DrawChip(g, chip, Tr(L"置顶", L"Pinned"), L"pinned", 68, 116, 48);
    DrawChip(g, chip, Tr(L"文本", L"Text"), L"text", 122, 116, 46);
    DrawChip(g, chip, Tr(L"图片", L"Image"), L"image", 174, 116, 46);
    DrawChip(g, chip, Tr(L"文件", L"Files"), L"files", 226, 116, 46);
    DrawChip(g, chip, Tr(L"更多", L"More"), L"other", 278, 116, 46);

    auto indices = FilteredIndices();
    int listTop = 154;
    int listBottom = 548;
    int y = listTop - g_scroll;
    const int rowH = 76;
    for (size_t n = 0; n < indices.size(); ++n) {
        size_t i = indices[n];
        const auto& e = g_entries[i];
        if (y + rowH >= listTop && y <= listBottom) {
            RectF r(14, (REAL)y, APP_WIDTH - 28.0f, rowH - 8.0f);
            FillRound(g, r, 10.0f, p.row, p.border);
            RectF badge(26, (REAL)y + 13, 48, 22);
            FillRound(g, badge, 8.0f, p.accentSoft, Color(0, 0, 0, 0));
            DrawStringFit(g, KindLabel(e.kind), small, badge, p.accent, StringAlignmentCenter);
            DrawStringFit(g, e.preview, rowTitle, RectF(84, (REAL)y + 10, 206, 24), p.text);
            DrawStringFit(g, TimeLabel(e.fileTime), small, RectF(84, (REAL)y + 36, 90, 20), p.muted);
            DrawStringFit(g, e.pinned ? Tr(L"已置顶", L"Pinned") : L"", small, RectF(174, (REAL)y + 36, 80, 20), p.accent);
            DrawStringFit(g, e.pinned ? L"★" : L"☆", body, RectF(304, (REAL)y + 19, 24, 24), e.pinned ? p.accent : p.muted, StringAlignmentCenter);
            DrawStringFit(g, L"×", body, RectF(340, (REAL)y + 19, 24, 24), p.danger, StringAlignmentCenter);
            RECT rowRc{ 14, y, APP_WIDTH - 14, y + rowH - 8 };
            RECT pinRc{ 300, y + 14, 332, y + 54 };
            RECT delRc{ 336, y + 14, 370, y + 54 };
            AddAction(ActRow, rowRc, i);
            AddAction(ActPin, pinRc, i);
            AddAction(ActDelete, delRc, i);
        }
        y += rowH;
    }
    if (indices.empty()) {
        DrawStringFit(g, Tr(L"没有找到记录", L"No items found"), body, RectF(0, 290, APP_WIDTH, 30), p.muted, StringAlignmentCenter);
    }
    int maxScroll = std::max(0, (int)indices.size() * rowH - (listBottom - listTop));
    g_scroll = std::max(0, std::min(g_scroll, maxScroll));

    DrawButton(g, body, Tr(L"进入群聊", L"Group chat"), 16, 562, 170, ActGroup);
    DrawButton(g, body, Tr(L"打赏", L"Reward"), 206, 562, 170, ActReward);
    EndPaint(hwnd, &ps);
}

void ApplyPopupRegion(HWND hwnd) {
    HRGN rgn = CreateRoundRectRgn(0, 0, APP_WIDTH + 1, APP_HEIGHT + 1, 24, 24);
    SetWindowRgn(hwnd, rgn, TRUE);
}

void UpdateSearchBox() {
    if (!g_search) return;
    MoveWindow(g_search, 16, 74, 360, 32, TRUE);
    SendMessageW(g_search, EM_SETCUEBANNER, FALSE, (LPARAM)Tr(L"搜索历史记录", L"Search history").c_str());
}

void ShowQrWindow(const std::wstring& title, const std::wstring& fileName);

void HandleAction(const Action& action) {
    switch (action.type) {
        case ActRow:
            if (action.index < g_entries.size()) {
                RestoreEntry(g_entries[action.index]);
                ShowWindow(g_popup, SW_HIDE);
            }
            break;
        case ActPin:
            if (action.index < g_entries.size()) {
                g_entries[action.index].pinned = !g_entries[action.index].pinned;
                SaveHistory();
            }
            break;
        case ActDelete:
            if (action.index < g_entries.size()) {
                g_entries.erase(g_entries.begin() + (ptrdiff_t)action.index);
                SaveHistory();
            }
            break;
        case ActFilter:
            g_filter = action.value;
            g_scroll = 0;
            break;
        case ActTheme:
            g_settings.theme = g_settings.theme == ThemeMode::Dark ? ThemeMode::Light : ThemeMode::Dark;
            SaveSettings();
            ReportAsync(L"theme_change");
            break;
        case ActLanguage:
            g_settings.language = g_settings.language == AppLanguage::Zh ? AppLanguage::En : AppLanguage::Zh;
            SaveSettings();
            UpdateSearchBox();
            ReportAsync(L"language_change");
            break;
        case ActGroup:
            ShowQrWindow(Tr(L"进入群聊", L"Group chat"), L"GroupChat.jpg");
            break;
        case ActReward:
            ShowQrWindow(Tr(L"打赏", L"Reward"), L"Reward.jpg");
            break;
        case ActClose:
            ShowWindow(g_popup, SW_HIDE);
            return;
    }
    InvalidateRect(g_popup, nullptr, TRUE);
}

LRESULT CALLBACK PopupProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
        case WM_CREATE:
            g_search = CreateWindowExW(0, L"EDIT", L"", WS_CHILD | WS_VISIBLE | ES_AUTOHSCROLL,
                16, 74, 360, 32, hwnd, (HMENU)11, g_inst, nullptr);
            SendMessageW(g_search, WM_SETFONT, (WPARAM)GetStockObject(DEFAULT_GUI_FONT), TRUE);
            UpdateSearchBox();
            ApplyPopupRegion(hwnd);
            return 0;
        case WM_SIZE:
            ApplyPopupRegion(hwnd);
            UpdateSearchBox();
            return 0;
        case WM_COMMAND:
            if ((HWND)lp == g_search && HIWORD(wp) == EN_CHANGE) {
                int len = GetWindowTextLengthW(g_search);
                std::wstring text(len + 1, L'\0');
                GetWindowTextW(g_search, text.data(), len + 1);
                text.resize(len);
                g_query = text;
                g_scroll = 0;
                InvalidateRect(hwnd, nullptr, TRUE);
            }
            return 0;
        case WM_CTLCOLOREDIT: {
            auto p = Colors();
            SetTextColor((HDC)wp, RGB(p.text.GetR(), p.text.GetG(), p.text.GetB()));
            SetBkColor((HDC)wp, RGB(p.surface.GetR(), p.surface.GetG(), p.surface.GetB()));
            if (g_editBrush) DeleteObject(g_editBrush);
            g_editBrush = CreateSolidBrush(RGB(p.surface.GetR(), p.surface.GetG(), p.surface.GetB()));
            return (LRESULT)g_editBrush;
        }
        case WM_MOUSEWHEEL: {
            int delta = GET_WHEEL_DELTA_WPARAM(wp);
            g_scroll -= delta / 3;
            auto indices = FilteredIndices();
            int maxScroll = std::max(0, (int)indices.size() * 76 - (548 - 154));
            g_scroll = std::max(0, std::min(g_scroll, maxScroll));
            InvalidateRect(hwnd, nullptr, TRUE);
            return 0;
        }
        case WM_LBUTTONUP: {
            int x = GET_X_LPARAM(lp);
            int y = GET_Y_LPARAM(lp);
            for (auto it = g_actions.rbegin(); it != g_actions.rend(); ++it) {
                if (InRect(it->rc, x, y)) {
                    HandleAction(*it);
                    return 0;
                }
            }
            return 0;
        }
        case WM_PAINT:
            PaintPopup(hwnd);
            return 0;
        case WM_ACTIVATE:
            if (LOWORD(wp) == WA_INACTIVE) ShowWindow(hwnd, SW_HIDE);
            return 0;
        case WM_CLOSE:
            ShowWindow(hwnd, SW_HIDE);
            return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

void EnsurePopup() {
    if (g_popup) return;
    WNDCLASSW wc{};
    wc.lpfnWndProc = PopupProc;
    wc.hInstance = g_inst;
    wc.lpszClassName = L"CopyTrailPopup";
    wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
    RegisterClassW(&wc);
    g_popup = CreateWindowExW(WS_EX_TOOLWINDOW | WS_EX_TOPMOST, wc.lpszClassName, L"CopyTrail",
        WS_POPUP, CW_USEDEFAULT, CW_USEDEFAULT, APP_WIDTH, APP_HEIGHT,
        nullptr, nullptr, g_inst, nullptr);
}

void TogglePopup() {
    EnsurePopup();
    if (IsWindowVisible(g_popup)) {
        ShowWindow(g_popup, SW_HIDE);
        return;
    }
    POINT pt{};
    GetCursorPos(&pt);
    HMONITOR mon = MonitorFromPoint(pt, MONITOR_DEFAULTTONEAREST);
    MONITORINFO mi{ sizeof(mi) };
    GetMonitorInfoW(mon, &mi);
    RECT work = mi.rcWork;
    int x = std::max(work.left + 8, std::min(pt.x - APP_WIDTH + 44, work.right - APP_WIDTH - 8));
    int y = pt.y > work.bottom - 130 ? work.bottom - APP_HEIGHT - 10 : pt.y + 10;
    int minY = (int)work.top + 8;
    int maxY = (int)work.bottom - APP_HEIGHT - 8;
    y = std::max(minY, std::min(y, maxY));
    SetWindowPos(g_popup, HWND_TOPMOST, x, y, APP_WIDTH, APP_HEIGHT, SWP_SHOWWINDOW);
    SetForegroundWindow(g_popup);
    SetFocus(g_search);
    InvalidateRect(g_popup, nullptr, TRUE);
}

struct QrState {
    std::wstring title;
    std::wstring path;
};

LRESULT CALLBACK QrProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    if (msg == WM_CREATE) {
        auto cs = reinterpret_cast<CREATESTRUCTW*>(lp);
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, (LONG_PTR)cs->lpCreateParams);
        return 0;
    }
    auto state = reinterpret_cast<QrState*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    switch (msg) {
        case WM_PAINT: {
            PAINTSTRUCT ps{};
            HDC hdc = BeginPaint(hwnd, &ps);
            Graphics g(hdc);
            g.SetSmoothingMode(SmoothingModeAntiAlias);
            SolidBrush white(Color(255, 250, 250, 251));
            g.FillRectangle(&white, 0, 0, 440, 620);
            FontFamily family(L"Segoe UI");
            Font title(&family, 22, FontStyleBold, UnitPixel);
            DrawStringFit(g, state ? state->title : L"CopyTrail", title, RectF(0, 18, 440, 34), Color(255, 20, 24, 31), StringAlignmentCenter);
            if (state) {
                Image img(state->path.c_str());
                if (img.GetLastStatus() == Ok) {
                    REAL maxW = 360;
                    REAL maxH = 500;
                    REAL iw = (REAL)img.GetWidth();
                    REAL ih = (REAL)img.GetHeight();
                    REAL scale = std::min(maxW / iw, maxH / ih);
                    REAL w = iw * scale;
                    REAL h = ih * scale;
                    RectF card((440 - w) / 2 - 12, 70, w + 24, h + 24);
                    FillRound(g, card, 16, Color(255, 255, 255, 255), Color(255, 226, 229, 235));
                    g.DrawImage(&img, RectF((440 - w) / 2, 82, w, h));
                }
            }
            EndPaint(hwnd, &ps);
            return 0;
        }
        case WM_DESTROY:
            delete state;
            return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

void ShowQrWindow(const std::wstring& title, const std::wstring& fileName) {
    WNDCLASSW wc{};
    wc.lpfnWndProc = QrProc;
    wc.hInstance = g_inst;
    wc.lpszClassName = L"CopyTrailQr";
    wc.hCursor = LoadCursor(nullptr, IDC_ARROW);
    wc.hIcon = LoadIconW(g_inst, MAKEINTRESOURCEW(IDI_APPICON));
    RegisterClassW(&wc);
    auto state = new QrState{ title, JoinPath(JoinPath(ExeDir(), L"Assets"), fileName) };
    HWND hwnd = CreateWindowExW(WS_EX_TOOLWINDOW, wc.lpszClassName, title.c_str(),
        WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU, CW_USEDEFAULT, CW_USEDEFAULT, 440, 620,
        g_popup, nullptr, g_inst, state);
    ShowWindow(hwnd, SW_SHOW);
    SetForegroundWindow(hwnd);
}

void InitTray(HWND hwnd) {
    ZeroMemory(&g_nid, sizeof(g_nid));
    g_nid.cbSize = sizeof(g_nid);
    g_nid.hWnd = hwnd;
    g_nid.uID = 1;
    g_nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
    g_nid.uCallbackMessage = WM_TRAY;
    g_nid.hIcon = LoadIconW(g_inst, MAKEINTRESOURCEW(IDI_APPICON));
    wcscpy_s(g_nid.szTip, L"CopyTrail");
    Shell_NotifyIconW(NIM_ADD, &g_nid);
}

void ShowTrayMenu(HWND hwnd) {
    HMENU menu = CreatePopupMenu();
    AppendMenuW(menu, MF_STRING, 1, Tr(L"打开 CopyTrail", L"Open CopyTrail").c_str());
    AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
    AppendMenuW(menu, MF_STRING, 2, Tr(L"退出", L"Quit").c_str());
    POINT pt{};
    GetCursorPos(&pt);
    SetForegroundWindow(hwnd);
    int cmd = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY, pt.x, pt.y, 0, hwnd, nullptr);
    DestroyMenu(menu);
    if (cmd == 1) TogglePopup();
    if (cmd == 2) PostQuitMessage(0);
}

LRESULT CALLBACK HiddenProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
        case WM_CREATE:
            g_hidden = hwnd;
            AddClipboardFormatListener(hwnd);
            InitTray(hwnd);
            ReportAsync(L"launch");
            return 0;
        case WM_CLIPBOARDUPDATE:
            CaptureClipboard();
            return 0;
        case WM_TRAY:
            if (LOWORD(lp) == WM_LBUTTONUP) TogglePopup();
            if (LOWORD(lp) == WM_RBUTTONUP) ShowTrayMenu(hwnd);
            return 0;
        case WM_DESTROY:
            RemoveClipboardFormatListener(hwnd);
            Shell_NotifyIconW(NIM_DELETE, &g_nid);
            PostQuitMessage(0);
            return 0;
    }
    return DefWindowProcW(hwnd, msg, wp, lp);
}

int APIENTRY wWinMain(HINSTANCE hInstance, HINSTANCE, LPWSTR, int) {
    g_inst = hInstance;
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    INITCOMMONCONTROLSEX icc{ sizeof(icc), ICC_STANDARD_CLASSES };
    InitCommonControlsEx(&icc);
    GdiplusStartupInput gdiplusStartupInput;
    GdiplusStartup(&g_gdiplusToken, &gdiplusStartupInput, nullptr);

    LoadSettings();
    LoadHistory();

    WNDCLASSW wc{};
    wc.lpfnWndProc = HiddenProc;
    wc.hInstance = hInstance;
    wc.lpszClassName = L"CopyTrailHidden";
    wc.hIcon = LoadIconW(hInstance, MAKEINTRESOURCEW(IDI_APPICON));
    RegisterClassW(&wc);

    HWND hwnd = CreateWindowExW(0, wc.lpszClassName, L"CopyTrail", WS_OVERLAPPEDWINDOW,
        0, 0, 0, 0, nullptr, nullptr, hInstance, nullptr);
    if (!hwnd) return 1;

    MSG msg{};
    while (GetMessageW(&msg, nullptr, 0, 0)) {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }

    if (g_editBrush) DeleteObject(g_editBrush);
    GdiplusShutdown(g_gdiplusToken);
    CoUninitialize();
    return 0;
}
