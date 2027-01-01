#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif

#include <winsock2.h>
#include <ws2tcpip.h>
#include <ws2bth.h>
#include <windows.h>
#include <bluetoothapis.h>
#include <mmsystem.h>
#include <shellapi.h>
#include <winhttp.h>
#include <wininet.h>

#include "sos_windows_plugin.h"

#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/event_sink.h>
#include <flutter/event_stream_handler_functions.h>
#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <functional>
#include <iterator>
#include <map>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace {

// {8f4f2a10-6b9e-4c45-9c12-7a8b9c0d1e2f}
constexpr GUID kSosRfcommUuid = {
    0x8f4f2a10, 0x6b9e, 0x4c45, {0x9c, 0x12, 0x7a, 0x8b, 0x9c, 0x0d, 0x1e, 0x2f}};

constexpr int kVoiceSampleRate = 8000;
constexpr int kVoiceBitsPerSample = 16;
constexpr int kVoiceChannels = 1;
constexpr int kVoiceFrameBytes = 1600;  // 100ms @ 8kHz mono PCM16
constexpr int kVoiceCaptureBufCount = 4;
constexpr int kVoiceOutPoolCount = 12;

int64_t NowMillis() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
             std::chrono::system_clock::now().time_since_epoch())
      .count();
}

std::string WideToUtf8(const std::wstring& wide) {
  if (wide.empty()) return {};
  int needed = WideCharToMultiByte(
      CP_UTF8, 0, wide.c_str(), static_cast<int>(wide.size()), nullptr, 0, nullptr, nullptr);
  if (needed <= 0) return {};
  std::string out(static_cast<size_t>(needed), '\0');
  WideCharToMultiByte(
      CP_UTF8, 0, wide.c_str(), static_cast<int>(wide.size()), &out[0], needed, nullptr, nullptr);
  return out;
}

std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return {};
  int needed = MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), nullptr, 0);
  if (needed <= 0) return {};
  std::wstring out(static_cast<size_t>(needed), L'\0');
  MultiByteToWideChar(
      CP_UTF8, 0, utf8.c_str(), static_cast<int>(utf8.size()), &out[0], needed);
  return out;
}

std::string FormatBthAddr(BTH_ADDR addr) {
  char buf[32] = {};
  std::snprintf(
      buf, sizeof(buf), "%02X:%02X:%02X:%02X:%02X:%02X",
      static_cast<unsigned>((addr >> 40) & 0xFF),
      static_cast<unsigned>((addr >> 32) & 0xFF),
      static_cast<unsigned>((addr >> 24) & 0xFF),
      static_cast<unsigned>((addr >> 16) & 0xFF),
      static_cast<unsigned>((addr >> 8) & 0xFF),
      static_cast<unsigned>(addr & 0xFF));
  return std::string(buf);
}

bool ParseBthAddr(const std::string& str, BTH_ADDR* out) {
  if (!out) return false;
  BTH_ADDR acc = 0;
  int nibbles = 0;
  for (unsigned char c : str) {
    int v = -1;
    if (c >= '0' && c <= '9') {
      v = c - '0';
    } else if (c >= 'a' && c <= 'f') {
      v = 10 + (c - 'a');
    } else if (c >= 'A' && c <= 'F') {
      v = 10 + (c - 'A');
    } else {
      continue;
    }
    acc = (acc << 4) | static_cast<BTH_ADDR>(v);
    ++nibbles;
    if (nibbles > 12) return false;
  }
  if (nibbles != 12) return false;
  *out = acc;
  return true;
}

std::string Base64Encode(const uint8_t* data, size_t len) {
  static constexpr char kTbl[] =
      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
  std::string out;
  out.reserve(((len + 2) / 3) * 4);
  for (size_t i = 0; i < len; i += 3) {
    uint32_t v = static_cast<uint32_t>(data[i]) << 16;
    if (i + 1 < len) v |= static_cast<uint32_t>(data[i + 1]) << 8;
    if (i + 2 < len) v |= static_cast<uint32_t>(data[i + 2]);
    out.push_back(kTbl[(v >> 18) & 0x3F]);
    out.push_back(kTbl[(v >> 12) & 0x3F]);
    out.push_back((i + 1 < len) ? kTbl[(v >> 6) & 0x3F] : '=');
    out.push_back((i + 2 < len) ? kTbl[v & 0x3F] : '=');
  }
  return out;
}

std::vector<uint8_t> Base64Decode(const std::string& b64) {
  static int8_t kDec[256];
  static bool init = false;
  if (!init) {
    std::memset(kDec, -1, sizeof(kDec));
    for (int i = 0; i < 26; ++i) {
      kDec['A' + i] = static_cast<int8_t>(i);
      kDec['a' + i] = static_cast<int8_t>(26 + i);
    }
    for (int i = 0; i < 10; ++i) {
      kDec['0' + i] = static_cast<int8_t>(52 + i);
    }
    kDec[static_cast<unsigned char>('+')] = 62;
    kDec[static_cast<unsigned char>('/')] = 63;
    init = true;
  }
  std::vector<uint8_t> out;
  out.reserve((b64.size() / 4) * 3);
  uint32_t val = 0;
  int bits = -8;
  for (unsigned char c : b64) {
    if (c == '=') break;
    int8_t d = kDec[c];
    if (d < 0) continue;
    val = (val << 6) | static_cast<uint32_t>(d);
    bits += 6;
    if (bits >= 0) {
      out.push_back(static_cast<uint8_t>((val >> bits) & 0xFF));
      bits -= 8;
    }
  }
  return out;
}

bool ExtractJsonStringField(const std::string& json, const std::string& key, std::string* out) {
  std::string pat1 = "\"" + key + "\":\"";
  std::string pat2 = "\"" + key + "\": \"";
  size_t pos = json.find(pat1);
  size_t start = 0;
  if (pos != std::string::npos) {
    start = pos + pat1.size();
  } else {
    pos = json.find(pat2);
    if (pos == std::string::npos) return false;
    start = pos + pat2.size();
  }
  std::string res;
  for (size_t i = start; i < json.size(); ++i) {
    char c = json[i];
    if (c == '\\' && i + 1 < json.size()) {
      res.push_back(json[i + 1]);
      ++i;
      continue;
    }
    if (c == '"') {
      if (out) *out = res;
      return true;
    }
    res.push_back(c);
  }
  return false;
}

bool ExtractJsonNumberField(const std::string& json, const std::string& key, double* out) {
  std::string pat1 = "\"" + key + "\":";
  size_t pos = json.find(pat1);
  if (pos == std::string::npos) return false;
  size_t i = pos + pat1.size();
  while (i < json.size() && (json[i] == ' ' || json[i] == '\t')) ++i;
  if (i >= json.size()) return false;
  const char* start = json.c_str() + i;
  char* end = nullptr;
  double val = std::strtod(start, &end);
  if (end == start) return false;
  if (out) *out = val;
  return true;
}

std::string EscapeJsonString(const std::string& s) {
  std::string out;
  out.reserve(s.size() + 4);
  for (char c : s) {
    if (c == '"' || c == '\\') {
      out.push_back('\\');
      out.push_back(c);
    } else if (c == '\n' || c == '\r') {
      out.push_back(' ');
    } else {
      out.push_back(c);
    }
  }
  return out;
}

const flutter::EncodableValue* FindMapValue(const flutter::EncodableMap* map, const char* key) {
  if (!map) return nullptr;
  auto it = map->find(flutter::EncodableValue(key));
  if (it == map->end()) return nullptr;
  return &it->second;
}

std::string GetArgString(const flutter::MethodCall<flutter::EncodableValue>& call,
                         const char* key,
                         const std::string& fallback = "") {
  const auto* map = std::get_if<flutter::EncodableMap>(call.arguments());
  const auto* val = FindMapValue(map, key);
  if (!val) return fallback;
  if (const auto* s = std::get_if<std::string>(val)) {
    return *s;
  }
  return fallback;
}

bool GetArgBool(const flutter::MethodCall<flutter::EncodableValue>& call,
                const char* key,
                bool fallback = false) {
  const auto* map = std::get_if<flutter::EncodableMap>(call.arguments());
  const auto* val = FindMapValue(map, key);
  if (!val) return fallback;
  if (const auto* b = std::get_if<bool>(val)) {
    return *b;
  }
  return fallback;
}

struct PeerConn {
  std::string address;
  std::string name;
  SOCKET sock = INVALID_SOCKET;
  std::mutex write_mu;
  std::atomic<bool> alive{true};
  std::atomic<int> last_rssi{0};
  std::thread reader_thread;
};

class SosWindowsController {
 public:
  SosWindowsController(flutter::BinaryMessenger* messenger, HWND hwnd)
      : hwnd_(hwnd) {
    BuildSirenWav();

    system_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
        messenger, "ai_omni_scanner/system", &flutter::StandardMethodCodec::GetInstance());
    system_channel_->SetMethodCallHandler(
        [this](const flutter::MethodCall<flutter::EncodableValue>& call,
               std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
          HandleSystemCall(call, std::move(result));
        });

    sos_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
        messenger, "com.kietphan.aiomniscanner/sos", &flutter::StandardMethodCodec::GetInstance());
    sos_channel_->SetMethodCallHandler(
        [this](const flutter::MethodCall<flutter::EncodableValue>& call,
               std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
          HandleSosCall(call, std::move(result));
        });

    events_channel_ = std::make_unique<flutter::EventChannel<flutter::EncodableValue>>(
        messenger, "com.kietphan.aiomniscanner/sos_events",
        &flutter::StandardMethodCodec::GetInstance());
    auto handler = std::make_unique<flutter::StreamHandlerFunctions<flutter::EncodableValue>>(
        [this](const flutter::EncodableValue* /*args*/,
               std::unique_ptr<flutter::EventSink<flutter::EncodableValue>>&& events)
            -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
          std::lock_guard<std::mutex> lock(sink_mu_);
          event_sink_ = std::move(events);
          return nullptr;
        },
        [this](const flutter::EncodableValue* /*args*/)
            -> std::unique_ptr<flutter::StreamHandlerError<flutter::EncodableValue>> {
          std::lock_guard<std::mutex> lock(sink_mu_);
          event_sink_.reset();
          return nullptr;
        });
    events_channel_->SetStreamHandler(std::move(handler));

    last_radio_ready_ = IsBluetoothRadioReady();
    send_thread_ = std::thread([this]() { SendWorkerLoop(); });
    bt_watch_thread_ = std::thread([this]() { BluetoothWatcherLoop(); });
  }

  ~SosWindowsController() {
    Shutdown();
  }

  void ProcessUiDispatch() {
    std::deque<std::function<void()>> tasks;
    {
      std::lock_guard<std::mutex> lock(ui_mu_);
      tasks.swap(ui_tasks_);
    }
    for (auto& fn : tasks) {
      if (fn) fn();
    }
  }

  void Shutdown() {
    if (shutting_down_.exchange(true)) return;
    send_cv_.notify_all();
    StopSiren();
    StopBtVoiceCapture();
    StopBtAudioPlayer();
    StopBluetoothMesh();
    if (send_thread_.joinable()) {
      send_thread_.join();
    }
    if (bt_watch_thread_.joinable()) {
      bt_watch_thread_.join();
    }
    if (scan_thread_.joinable()) {
      scan_thread_.join();
    }
    if (loc_thread_.joinable()) {
      loc_thread_.join();
    }
    if (wsa_initialized_) {
      WSACleanup();
      wsa_initialized_ = false;
    }
    {
      std::lock_guard<std::mutex> lock(sink_mu_);
      event_sink_.reset();
    }
  }

 private:
  void PostUiTask(std::function<void()> task) {
    if (shutting_down_) return;
    {
      std::lock_guard<std::mutex> lock(ui_mu_);
      ui_tasks_.push_back(std::move(task));
    }
    if (hwnd_ != nullptr && ::IsWindow(hwnd_)) {
      ::PostMessageW(hwnd_, kMsgSosDispatchUi, 0, 0);
    }
  }

  void EmitEvent(flutter::EncodableMap ev) {
    PostUiTask([this, ev = std::move(ev)]() mutable {
      std::lock_guard<std::mutex> lock(sink_mu_);
      if (event_sink_) {
        event_sink_->Success(flutter::EncodableValue(std::move(ev)));
      }
    });
  }

  void EnsureWsa() {
    if (!wsa_initialized_) {
      WSADATA wsa = {};
      if (WSAStartup(MAKEWORD(2, 2), &wsa) == 0) {
        wsa_initialized_ = true;
      }
    }
  }

  static std::string LocalComputerNameUtf8() {
    wchar_t buf[MAX_COMPUTERNAME_LENGTH + 2] = {};
    DWORD sz = static_cast<DWORD>(std::size(buf));
    if (::GetComputerNameW(buf, &sz) && sz > 0) {
      return WideToUtf8(std::wstring(buf, sz));
    }
    return "SOS PC";
  }

  static bool IsBluetoothRadioReady() {
    BLUETOOTH_FIND_RADIO_PARAMS params = {sizeof(BLUETOOTH_FIND_RADIO_PARAMS)};
    HANDLE hRadio = nullptr;
    HBLUETOOTH_RADIO_FIND hFind = BluetoothFindFirstRadio(&params, &hRadio);
    if (!hFind) return false;
    bool ready = false;
    do {
      if (hRadio != nullptr) {
        BLUETOOTH_RADIO_INFO rInfo = {};
        rInfo.dwSize = sizeof(BLUETOOTH_RADIO_INFO);
        if (BluetoothGetRadioInfo(hRadio, &rInfo) == ERROR_SUCCESS) {
          ready = true;
        }
        CloseHandle(hRadio);
        hRadio = nullptr;
      }
      if (ready) break;
    } while (BluetoothFindNextRadio(hFind, &hRadio));
    BluetoothFindRadioClose(hFind);
    return ready;
  }

  void HandleSystemCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
    if (call.method_name() == "openUrl") {
      std::string url = GetArgString(call, "url");
      if (url.empty()) {
        result->Error("INVALID_URL", "Empty URL");
        return;
      }
      std::wstring wurl = Utf8ToWide(url);
      HINSTANCE h = ::ShellExecuteW(nullptr, L"open", wurl.c_str(), nullptr, nullptr, SW_SHOWNORMAL);
      bool ok = reinterpret_cast<uintptr_t>(h) > 32;
      result->Success(flutter::EncodableValue(ok));
      return;
    }
    result->NotImplemented();
  }

  void HandleSosCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
    const std::string& m = call.method_name();

    if (m == "requestSosPermissions") {
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "getLocalDeviceName") {
      result->Success(flutter::EncodableValue(LocalComputerNameUtf8()));
      return;
    }
    if (m == "isBluetoothEnabled") {
      result->Success(flutter::EncodableValue(IsBluetoothRadioReady()));
      return;
    }
    if (m == "requestEnableBluetooth") {
      bool ready = IsBluetoothRadioReady();
      if (!ready) {
        ::ShellExecuteW(nullptr, L"open", L"ms-settings:bluetooth", nullptr, nullptr, SW_SHOWNORMAL);
      }
      result->Success(flutter::EncodableValue(ready));
      return;
    }
    if (m == "hasNetwork") {
      DWORD flags = 0;
      BOOL conn = ::InternetGetConnectedState(&flags, 0);
      result->Success(flutter::EncodableValue(conn == TRUE));
      return;
    }
    if (m == "getCurrentLocation") {
      auto shared_res =
          std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(result.release());
      FetchLocationAsync(shared_res);
      return;
    }
    if (m == "startSiren") {
      StartSiren();
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "stopSiren") {
      StopSiren();
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "startBluetoothMesh") {
      wanted_mesh_ = true;
      bool ok = StartBluetoothMesh();
      result->Success(flutter::EncodableValue(ok));
      return;
    }
    if (m == "stopBluetoothMesh") {
      wanted_mesh_ = false;
      StopBluetoothMesh();
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "startSosAutoGroup") {
      auto_group_ = true;
      TriggerScanAsync(true);
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "stopSosAutoGroup") {
      auto_group_ = false;
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "scanBluetoothDevices") {
      TriggerScanAsync(auto_group_.load());
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "stopBluetoothScan") {
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "connectBluetoothDevice") {
      std::string addr = GetArgString(call, "address");
      auto shared_res =
          std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>>(result.release());
      ConnectDeviceAsync(addr, shared_res);
      return;
    }
    if (m == "disconnectBluetoothDevice") {
      DisconnectAllPeers();
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "sendBluetoothMessage" || m == "sendBluetoothRaw") {
      std::string payload = GetArgString(call, "payload");
      bool bleOnly = GetArgBool(call, "bleOnly", false);
      if (m == "sendBluetoothMessage" && bleOnly) {
        result->Success(flutter::EncodableValue(HasAnyPeer()));
        return;
      }
      bool ok = EnqueueRfcommSend(payload);
      result->Success(flutter::EncodableValue(ok));
      return;
    }
    if (m == "startLiveSignalMonitor" || m == "stopLiveSignalMonitor") {
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "startBtVoiceCapture") {
      std::string sender = GetArgString(call, "sender", LocalComputerNameUtf8());
      bool ok = StartBtVoiceCapture(sender);
      result->Success(flutter::EncodableValue(ok));
      return;
    }
    if (m == "stopBtVoiceCapture") {
      StopBtVoiceCapture();
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "stopBtAudioPlayer") {
      StopBtAudioPlayer();
      result->Success(flutter::EncodableValue(true));
      return;
    }
    if (m == "sendDirectSms" || m == "makeDirectCall" ||
        m == "startMorseFlash" || m == "stopMorseFlash" ||
        m == "canDrawOverlays" || m == "requestOverlayPermission" ||
        m == "isFloatingSosRunning" || m == "startFloatingSosService" ||
        m == "stopFloatingSosService" || m == "startCompass" || m == "stopCompass") {
      result->Success(flutter::EncodableValue(false));
      return;
    }
    result->NotImplemented();
  }

  // ================= SIREN (IN-MEMORY SYNTHESIZED WAV) =================

  void BuildSirenWav() {
    constexpr uint32_t sample_rate = 16000;
    constexpr uint32_t seconds = 2;
    constexpr uint32_t num_samples = sample_rate * seconds;
    constexpr uint32_t data_bytes = num_samples * 2;
    siren_wav_.resize(44 + data_bytes);

    auto write32 = [this](size_t off, uint32_t v) {
      std::memcpy(&siren_wav_[off], &v, 4);
    };
    auto write16 = [this](size_t off, uint16_t v) {
      std::memcpy(&siren_wav_[off], &v, 2);
    };

    std::memcpy(&siren_wav_[0], "RIFF", 4);
    write32(4, 36 + data_bytes);
    std::memcpy(&siren_wav_[8], "WAVEfmt ", 8);
    write32(16, 16);
    write16(20, 1);  // PCM
    write16(22, 1);  // Mono
    write32(24, sample_rate);
    write32(28, sample_rate * 2);
    write16(32, 2);
    write16(34, 16);
    std::memcpy(&siren_wav_[36], "data", 4);
    write32(40, data_bytes);

    double phase = 0.0;
    constexpr double two_pi = 6.283185307179586;
    for (uint32_t i = 0; i < num_samples; ++i) {
      double t = static_cast<double>(i) / static_cast<double>(sample_rate);
      double sweep = 0.5 - 0.5 * std::cos(two_pi * 1.0 * t);  // 1 Hz cycle
      double freq = 680.0 + 620.0 * sweep;
      phase += two_pi * freq / static_cast<double>(sample_rate);
      if (phase > two_pi) phase -= two_pi;
      int16_t s = static_cast<int16_t>(std::sin(phase) * 29000.0);
      std::memcpy(&siren_wav_[44 + static_cast<size_t>(i) * 2], &s, 2);
    }
  }

  void StartSiren() {
    if (siren_playing_.exchange(true)) return;
    if (!siren_wav_.empty()) {
      ::PlaySoundW(reinterpret_cast<LPCWSTR>(siren_wav_.data()),
                   nullptr, SND_MEMORY | SND_ASYNC | SND_LOOP);
    }
  }

  void StopSiren() {
    if (!siren_playing_.exchange(false)) return;
    ::PlaySoundW(nullptr, nullptr, 0);
  }

  // ================= LOCATION (WINHTTP IP GEOLOCATION FALLBACK) =================

  void FetchLocationAsync(
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> res) {
    if (loc_thread_.joinable()) {
      loc_thread_.join();
    }
    loc_thread_ = std::thread([this, res]() {
      double lat = 0.0;
      double lng = 0.0;
      bool found = false;

      HINTERNET hSession = ::WinHttpOpen(
          L"AiOmniScanner/1.0", WINHTTP_ACCESS_TYPE_DEFAULT_PROXY,
          WINHTTP_NO_PROXY_NAME, WINHTTP_NO_PROXY_BYPASS, 0);
      if (hSession) {
        ::WinHttpSetTimeouts(hSession, 4000, 4000, 4000, 4000);
        HINTERNET hConn = ::WinHttpConnect(hSession, L"ip-api.com", INTERNET_DEFAULT_HTTP_PORT, 0);
        if (hConn) {
          HINTERNET hReq = ::WinHttpOpenRequest(
              hConn, L"GET", L"/json/?fields=status,lat,lon", nullptr,
              WINHTTP_NO_REFERER, WINHTTP_DEFAULT_ACCEPT_TYPES, 0);
          if (hReq) {
            if (::WinHttpSendRequest(hReq, WINHTTP_NO_ADDITIONAL_HEADERS, 0, nullptr, 0, 0, 0) &&
                ::WinHttpReceiveResponse(hReq, nullptr)) {
              std::string body;
              DWORD avail = 0;
              while (::WinHttpQueryDataAvailable(hReq, &avail) && avail > 0) {
                std::string chunk(avail, '\0');
                DWORD read_bytes = 0;
                if (::WinHttpReadData(hReq, &chunk[0], avail, &read_bytes) && read_bytes > 0) {
                  body.append(chunk.data(), read_bytes);
                } else {
                  break;
                }
              }
              if (ExtractJsonNumberField(body, "lat", &lat) &&
                  ExtractJsonNumberField(body, "lon", &lng)) {
                found = true;
              }
            }
            ::WinHttpCloseHandle(hReq);
          }
          ::WinHttpCloseHandle(hConn);
        }
        ::WinHttpCloseHandle(hSession);
      }

      if (found) {
        std::lock_guard<std::mutex> lock(loc_mu_);
        cached_lat_ = lat;
        cached_lng_ = lng;
        has_cached_loc_ = true;
      } else {
        std::lock_guard<std::mutex> lock(loc_mu_);
        if (has_cached_loc_) {
          lat = cached_lat_;
          lng = cached_lng_;
          found = true;
        }
      }

      PostUiTask([res, found, lat, lng]() {
        if (!found) {
          res->Success(flutter::EncodableValue());
          return;
        }
        flutter::EncodableMap map;
        map[flutter::EncodableValue("lat")] = flutter::EncodableValue(lat);
        map[flutter::EncodableValue("lng")] = flutter::EncodableValue(lng);
        map[flutter::EncodableValue("accuracy")] = flutter::EncodableValue(5000.0);
        map[flutter::EncodableValue("timestamp")] = flutter::EncodableValue(NowMillis());
        res->Success(flutter::EncodableValue(std::move(map)));
      });
    });
  }

  // ================= BLUETOOTH RFCOMM SERVER + DISCOVERY + PEERS =================

  bool StartBluetoothMesh() {
    if (mesh_active_.load()) return true;
    EnsureWsa();
    if (!wsa_initialized_ || !IsBluetoothRadioReady()) return false;

    SOCKET lsock = ::WSASocketW(AF_BTH, SOCK_STREAM, BTHPROTO_RFCOMM, nullptr, 0, 0);
    if (lsock == INVALID_SOCKET) return false;

    SOCKADDR_BTH sa = {};
    sa.addressFamily = AF_BTH;
    sa.btAddr = 0;
    sa.port = BT_PORT_ANY;
    if (::bind(lsock, reinterpret_cast<const sockaddr*>(&sa), sizeof(sa)) != 0) {
      ::closesocket(lsock);
      return false;
    }

    int sa_len = sizeof(sa);
    if (::getsockname(lsock, reinterpret_cast<sockaddr*>(&sa), &sa_len) != 0) {
      ::closesocket(lsock);
      return false;
    }

    if (::listen(lsock, 4) != 0) {
      ::closesocket(lsock);
      return false;
    }

    CSADDR_INFO csaddr = {};
    csaddr.LocalAddr.lpSockaddr = reinterpret_cast<LPSOCKADDR>(&sa);
    csaddr.LocalAddr.iSockaddrLength = sa_len;
    csaddr.RemoteAddr = csaddr.LocalAddr;
    csaddr.iSocketType = SOCK_STREAM;
    csaddr.iProtocol = BTHPROTO_RFCOMM;

    GUID svc_guid = kSosRfcommUuid;
    wchar_t svc_name[] = L"AI Omni SOS";
    wchar_t svc_comment[] = L"AI Omni SOS RFCOMM";

    WSAQUERYSETW qs = {};
    qs.dwSize = sizeof(qs);
    qs.lpszServiceInstanceName = svc_name;
    qs.lpServiceClassId = &svc_guid;
    qs.lpszComment = svc_comment;
    qs.dwNameSpace = NS_BTH;
    qs.dwNumberOfCsAddrs = 1;
    qs.lpcsaBuffer = &csaddr;

    if (::WSASetServiceW(&qs, RNRSERVICE_REGISTER, 0) != 0) {
      ::closesocket(lsock);
      return false;
    }

    listen_sock_ = lsock;
    mesh_active_ = true;
    accept_thread_ = std::thread([this]() { AcceptLoop(); });
    return true;
  }

  void StopBluetoothMesh() {
    mesh_active_ = false;
    SOCKET ls = listen_sock_.exchange(INVALID_SOCKET);
    if (ls != INVALID_SOCKET) {
      ::closesocket(ls);
    }
    if (accept_thread_.joinable()) {
      accept_thread_.join();
    }
    DisconnectAllPeers();
  }

  void AcceptLoop() {
    while (mesh_active_.load() && !shutting_down_.load()) {
      SOCKET ls = listen_sock_.load();
      if (ls == INVALID_SOCKET) break;
      fd_set rfds;
      FD_ZERO(&rfds);
      FD_SET(ls, &rfds);
      timeval tv = {0, 250000};
      int sel = ::select(0, &rfds, nullptr, nullptr, &tv);
      if (sel <= 0 || !mesh_active_.load()) continue;

      SOCKADDR_BTH remote_sa = {};
      int remote_len = sizeof(remote_sa);
      SOCKET client = ::accept(ls, reinterpret_cast<sockaddr*>(&remote_sa), &remote_len);
      if (client == INVALID_SOCKET) continue;

      std::string addr = FormatBthAddr(remote_sa.btAddr);
      std::string name = LookupDeviceName(remote_sa.btAddr);
      if (name.empty()) name = addr;
      AttachPeer(client, addr, name);
    }
  }

  static std::string LookupDeviceName(BTH_ADDR bt_addr) {
    BLUETOOTH_DEVICE_INFO info = {};
    info.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
    info.Address.ullLong = bt_addr;
    if (::BluetoothGetDeviceInfo(nullptr, &info) == ERROR_SUCCESS && info.szName[0] != L'\0') {
      return WideToUtf8(std::wstring(info.szName));
    }
    return {};
  }

  static bool QuerySosRfcommPort(BTH_ADDR bt_addr, ULONG* out_port) {
    GUID svc_uuid = kSosRfcommUuid;
    std::wstring ctx_str = L"(" + Utf8ToWide(FormatBthAddr(bt_addr)) + L")";
    std::vector<wchar_t> ctx_buf(ctx_str.begin(), ctx_str.end());
    ctx_buf.push_back(L'\0');

    WSAQUERYSETW qs = {};
    qs.dwSize = sizeof(qs);
    qs.lpServiceClassId = &svc_uuid;
    qs.dwNameSpace = NS_BTH;
    qs.lpszContext = ctx_buf.data();

    HANDLE hLookup = nullptr;
    DWORD flags = LUP_FLUSHCACHE | LUP_RETURN_ADDR;
    if (::WSALookupServiceBeginW(&qs, flags, &hLookup) != 0) {
      return false;
    }

    bool found = false;
    std::vector<uint8_t> buf(4096);
    DWORD buf_len = static_cast<DWORD>(buf.size());
    auto* res = reinterpret_cast<WSAQUERYSETW*>(buf.data());
    if (::WSALookupServiceNextW(hLookup, flags, &buf_len, res) == 0) {
      if (res->dwNumberOfCsAddrs > 0 && res->lpcsaBuffer &&
          res->lpcsaBuffer[0].RemoteAddr.lpSockaddr &&
          res->lpcsaBuffer[0].RemoteAddr.iSockaddrLength >= static_cast<int>(sizeof(SOCKADDR_BTH))) {
        const auto* sa = reinterpret_cast<const SOCKADDR_BTH*>(
            res->lpcsaBuffer[0].RemoteAddr.lpSockaddr);
        if (out_port) *out_port = sa->port;
        found = true;
      }
    }
    ::WSALookupServiceEnd(hLookup);
    return found;
  }

  void BluetoothWatcherLoop() {
    while (!shutting_down_.load()) {
      for (int i = 0; i < 15 && !shutting_down_.load(); ++i) {
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
      }
      if (shutting_down_.load()) break;

      bool ready = IsBluetoothRadioReady();
      bool prev = last_radio_ready_.exchange(ready);
      if (ready != prev) {
        flutter::EncodableMap ev;
        ev[flutter::EncodableValue("event")] = flutter::EncodableValue("bt_state");
        ev[flutter::EncodableValue("enabled")] = flutter::EncodableValue(ready);
        EmitEvent(std::move(ev));

        if (!ready) {
          StopBluetoothMesh();
          std::lock_guard<std::mutex> lock(cache_mu_);
          miss_counts_.clear();
          known_ports_.clear();
        } else if (wanted_mesh_.load()) {
          if (StartBluetoothMesh()) {
            TriggerScanAsync(auto_group_.load());
          }
        }
      }
    }
  }

  void TriggerScanAsync(bool auto_connect) {
    if (scanning_.exchange(true)) return;
    if (scan_thread_.joinable()) {
      scan_thread_.join();
    }
    scan_thread_ = std::thread([this, auto_connect]() {
      EnsureWsa();
      if (!IsBluetoothRadioReady()) {
        flutter::EncodableMap done;
        done[flutter::EncodableValue("event")] = flutter::EncodableValue("bt_scan_done");
        EmitEvent(std::move(done));
        scanning_ = false;
        return;
      }

      struct Candidate {
        BTH_ADDR bt_addr = 0;
        std::string addr;
        std::string name;
        bool bonded = false;
      };
      std::map<std::string, Candidate> candidates;
      std::map<std::string, bool> seen_sos_this_scan;

      // Re-emit currently connected peers right away so UI stays synced.
      {
        std::lock_guard<std::mutex> lock(peers_mu_);
        for (const auto& p : peers_) {
          if (!p->alive.load()) continue;
          seen_sos_this_scan[p->address] = true;
          int r = p->last_rssi.load();
          EmitBtDevice(p->name, p->address, true, r < 0 ? r : 0);
        }
      }

      // Collect all candidates first, then close inquiry handle BEFORE SDP queries
      // so Windows Bluetooth stack does not drop SDP while inquiry is active.
      for (int pass = 0; pass < 2 && !shutting_down_.load(); ++pass) {
        bool inquiry = (pass == 1);
        BLUETOOTH_DEVICE_SEARCH_PARAMS sp = {};
        sp.dwSize = sizeof(BLUETOOTH_DEVICE_SEARCH_PARAMS);
        sp.fReturnAuthenticated = TRUE;
        sp.fReturnRemembered = TRUE;
        sp.fReturnConnected = TRUE;
        sp.fReturnUnknown = inquiry ? TRUE : FALSE;
        sp.fIssueInquiry = inquiry ? TRUE : FALSE;
        sp.cTimeoutMultiplier = inquiry ? 2 : 0;

        BLUETOOTH_DEVICE_INFO info = {};
        info.dwSize = sizeof(BLUETOOTH_DEVICE_INFO);
        HBLUETOOTH_DEVICE_FIND hFind = ::BluetoothFindFirstDevice(&sp, &info);
        if (!hFind) continue;

        do {
          if (shutting_down_.load()) break;
          DWORD major = (info.ulClassofDevice >> 8) & 0x1F;
          // Skip accessories (Audio/Video=4, Peripheral=5, Imaging=6, Wearable=7, Toy=8)
          if (major == 4 || major == 5 || major == 6 || major == 7 || major == 8) {
            continue;
          }
          std::string addr = FormatBthAddr(info.Address.ullLong);
          if (seen_sos_this_scan.count(addr) || candidates.count(addr)) continue;

          Candidate c;
          c.bt_addr = info.Address.ullLong;
          c.addr = addr;
          c.name = info.szName[0] != L'\0'
              ? WideToUtf8(std::wstring(info.szName))
              : addr;
          c.bonded = (info.fRemembered == TRUE);
          candidates[addr] = std::move(c);
        } while (::BluetoothFindNextDevice(hFind, &info));

        ::BluetoothFindDeviceClose(hFind);
      }

      if (!candidates.empty() && !shutting_down_.load()) {
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
      }

      for (const auto& kv : candidates) {
        if (shutting_down_.load()) break;
        const Candidate& c = kv.second;
        ULONG port = 0;
        bool has_sos = QuerySosRfcommPort(c.bt_addr, &port);
        if (!has_sos && !shutting_down_.load()) {
          std::this_thread::sleep_for(std::chrono::milliseconds(120));
          has_sos = QuerySosRfcommPort(c.bt_addr, &port);
        }
        if (!has_sos) continue;

        {
          std::lock_guard<std::mutex> lock(cache_mu_);
          known_ports_[c.addr] = port;
          known_names_[c.addr] = c.name;
          miss_counts_[c.addr] = 0;
        }
        seen_sos_this_scan[c.addr] = true;
        EmitBtDevice(c.name, c.addr, c.bonded, 0);

        if (auto_connect && !IsAddressConnected(c.addr)) {
          ConnectByBthAddr(c.bt_addr, port, c.addr, c.name);
        }
      }

      // 2-miss hysteresis: remove only when genuinely out of range / SOS app closed twice in a row.
      std::vector<std::string> lost_addrs;
      {
        std::lock_guard<std::mutex> lock(cache_mu_);
        for (auto it = miss_counts_.begin(); it != miss_counts_.end();) {
          if (seen_sos_this_scan.count(it->first) || IsAddressConnected(it->first)) {
            it->second = 0;
            ++it;
          } else {
            it->second += 1;
            if (it->second >= 2) {
              lost_addrs.push_back(it->first);
              known_ports_.erase(it->first);
              it = miss_counts_.erase(it);
            } else {
              ++it;
            }
          }
        }
      }
      for (const auto& lost : lost_addrs) {
        flutter::EncodableMap lev;
        lev[flutter::EncodableValue("event")] = flutter::EncodableValue("bt_device_lost");
        lev[flutter::EncodableValue("address")] = flutter::EncodableValue(lost);
        EmitEvent(std::move(lev));
      }

      flutter::EncodableMap done;
      done[flutter::EncodableValue("event")] = flutter::EncodableValue("bt_scan_done");
      EmitEvent(std::move(done));
      scanning_ = false;
    });
  }

  void EmitBtDevice(const std::string& name, const std::string& addr, bool bonded, int rssi) {
    flutter::EncodableMap ev;
    ev[flutter::EncodableValue("event")] = flutter::EncodableValue("bt_device");
    ev[flutter::EncodableValue("name")] = flutter::EncodableValue(name);
    ev[flutter::EncodableValue("address")] = flutter::EncodableValue(addr);
    ev[flutter::EncodableValue("bonded")] = flutter::EncodableValue(bonded);
    ev[flutter::EncodableValue("isSosApp")] = flutter::EncodableValue(true);
    if (rssi < 0) {
      ev[flutter::EncodableValue("rssi")] = flutter::EncodableValue(rssi);
    }
    EmitEvent(std::move(ev));
  }

  void ConnectDeviceAsync(
      const std::string& addr,
      std::shared_ptr<flutter::MethodResult<flutter::EncodableValue>> res) {
    std::thread([this, addr, res]() {
      EnsureWsa();
      BTH_ADDR bth = 0;
      bool ok = false;
      if (ParseBthAddr(addr, &bth)) {
        ULONG port = 0;
        std::string name;
        {
          std::lock_guard<std::mutex> lock(cache_mu_);
          auto pit = known_ports_.find(addr);
          if (pit != known_ports_.end()) port = pit->second;
          auto nit = known_names_.find(addr);
          if (nit != known_names_.end()) name = nit->second;
        }
        if (port == 0) {
          QuerySosRfcommPort(bth, &port);
        }
        if (name.empty()) {
          name = LookupDeviceName(bth);
          if (name.empty()) name = addr;
        }
        ok = ConnectByBthAddr(bth, port, addr, name);
      }
      PostUiTask([res, ok]() {
        res->Success(flutter::EncodableValue(ok));
      });
    }).detach();
  }

  bool ConnectByBthAddr(BTH_ADDR bt_addr, ULONG port,
                        const std::string& addr, const std::string& name) {
    if (IsAddressConnected(addr)) {
      EmitGroupEvent("bt_connected", name, addr);
      return true;
    }
    SOCKET s = ::WSASocketW(AF_BTH, SOCK_STREAM, BTHPROTO_RFCOMM, nullptr, 0, 0);
    if (s == INVALID_SOCKET) return false;

    SOCKADDR_BTH sa = {};
    sa.addressFamily = AF_BTH;
    sa.btAddr = bt_addr;
    sa.port = port;
    if (port == 0) {
      sa.serviceClassId = kSosRfcommUuid;
    }

    if (::connect(s, reinterpret_cast<const sockaddr*>(&sa), sizeof(sa)) != 0) {
      ::closesocket(s);
      return false;
    }
    AttachPeer(s, addr, name);
    return true;
  }

  bool IsAddressConnected(const std::string& addr) {
    std::lock_guard<std::mutex> lock(peers_mu_);
    for (const auto& p : peers_) {
      if (p->alive.load() && _stricmp(p->address.c_str(), addr.c_str()) == 0) {
        return true;
      }
    }
    return false;
  }

  bool HasAnyPeer() {
    std::lock_guard<std::mutex> lock(peers_mu_);
    for (const auto& p : peers_) {
      if (p->alive.load()) return true;
    }
    return false;
  }

  void AttachPeer(SOCKET sock, const std::string& addr, const std::string& name) {
    auto peer = std::make_shared<PeerConn>();
    peer->address = addr;
    peer->name = name;
    peer->sock = sock;

    {
      std::lock_guard<std::mutex> lock(peers_mu_);
      for (const auto& existing : peers_) {
        if (existing->alive.load() && _stricmp(existing->address.c_str(), addr.c_str()) == 0) {
          ::closesocket(sock);
          EmitGroupEvent("bt_connected", existing->name, existing->address);
          return;
        }
      }
      peers_.push_back(peer);
    }

    EmitGroupEvent("bt_connected", name, addr);

    peer->reader_thread = std::thread([this, peer]() {
      std::string pending;
      char buf[4096];
      while (peer->alive.load() && !shutting_down_.load()) {
        int n = ::recv(peer->sock, buf, sizeof(buf), 0);
        if (n <= 0) break;
        pending.append(buf, static_cast<size_t>(n));
        size_t nl = std::string::npos;
        while ((nl = pending.find('\n')) != std::string::npos) {
          std::string line = pending.substr(0, nl);
          pending.erase(0, nl + 1);
          while (!line.empty() && (line.back() == '\r' || line.back() == ' ')) {
            line.pop_back();
          }
          if (!line.empty()) {
            HandleIncomingLine(peer, line);
          }
        }
      }
      RemovePeer(peer);
    });
  }

  void HandleIncomingLine(const std::shared_ptr<PeerConn>& peer, const std::string& line) {
    std::string tp;
    if (ExtractJsonStringField(line, "tp", &tp) && tp == "aud") {
      std::string b64;
      if (ExtractJsonStringField(line, "d", &b64) && !b64.empty()) {
        auto pcm = Base64Decode(b64);
        PlayVoicePcm(pcm.data(), pcm.size());
      }
      return;
    }

    double rssi_val = 0.0;
    if (ExtractJsonNumberField(line, "r", &rssi_val) && rssi_val < 0.0 && rssi_val > -120.0) {
      int ir = static_cast<int>(std::llround(rssi_val));
      peer->last_rssi.store(ir);
      flutter::EncodableMap sig;
      sig[flutter::EncodableValue("event")] = flutter::EncodableValue("bt_signal_rssi");
      sig[flutter::EncodableValue("name")] = flutter::EncodableValue(peer->name);
      sig[flutter::EncodableValue("rssi")] = flutter::EncodableValue(ir);
      EmitEvent(std::move(sig));
    }

    double ping_flag = 0.0;
    bool is_ping = ExtractJsonNumberField(line, "p", &ping_flag) && ping_flag == 1.0;
    if (is_ping) {
      std::string code_field;
      double sos_flag = 0.0;
      bool has_beacon = ExtractJsonStringField(line, "c", &code_field) ||
                        (ExtractJsonNumberField(line, "s", &sos_flag) && sos_flag == 1.0);
      if (!has_beacon) {
        return;
      }
    }
    if (!is_ping && !siren_playing_.load() && !voice_capturing_.load()) {
      ::MessageBeep(MB_OK);
    }

    int last_r = peer->last_rssi.load();
    flutter::EncodableMap ev;
    ev[flutter::EncodableValue("event")] = flutter::EncodableValue("bt_msg");
    ev[flutter::EncodableValue("raw")] = flutter::EncodableValue(line);
    ev[flutter::EncodableValue("rssi")] = flutter::EncodableValue(last_r < 0 ? last_r : -40);
    ev[flutter::EncodableValue("receivedAt")] = flutter::EncodableValue(NowMillis());
    EmitEvent(std::move(ev));
  }

  void RemovePeer(const std::shared_ptr<PeerConn>& peer) {
    bool was_present = false;
    {
      std::lock_guard<std::mutex> lock(peers_mu_);
      for (auto it = peers_.begin(); it != peers_.end(); ++it) {
        if (it->get() == peer.get()) {
          was_present = true;
          peers_.erase(it);
          break;
        }
      }
    }
    peer->alive = false;
    if (peer->sock != INVALID_SOCKET) {
      ::shutdown(peer->sock, SD_BOTH);
      ::closesocket(peer->sock);
      peer->sock = INVALID_SOCKET;
    }
    if (peer->reader_thread.joinable() &&
        peer->reader_thread.get_id() != std::this_thread::get_id()) {
      peer->reader_thread.join();
    } else if (peer->reader_thread.joinable()) {
      peer->reader_thread.detach();
    }
    if (was_present && !shutting_down_.load()) {
      if (!HasAnyPeer()) {
        StopBtVoiceCapture();
        StopBtAudioPlayer();
      }
      EmitGroupEvent("bt_disconnected", peer->name, peer->address);
    }
  }

  void DisconnectAllPeers() {
    std::vector<std::shared_ptr<PeerConn>> snapshot;
    {
      std::lock_guard<std::mutex> lock(peers_mu_);
      snapshot.swap(peers_);
    }
    bool had_any = !snapshot.empty();
    for (auto& p : snapshot) {
      p->alive = false;
      if (p->sock != INVALID_SOCKET) {
        ::shutdown(p->sock, SD_BOTH);
        ::closesocket(p->sock);
        p->sock = INVALID_SOCKET;
      }
      if (p->reader_thread.joinable()) {
        p->reader_thread.join();
      }
    }
    StopBtVoiceCapture();
    StopBtAudioPlayer();
    if (had_any && !shutting_down_.load()) {
      EmitGroupEvent("bt_disconnected", "", "");
    }
  }

  void EmitGroupEvent(const std::string& kind, const std::string& name, const std::string& addr) {
    flutter::EncodableList names;
    flutter::EncodableList addrs;
    {
      std::lock_guard<std::mutex> lock(peers_mu_);
      for (const auto& p : peers_) {
        if (!p->alive.load()) continue;
        names.push_back(flutter::EncodableValue(p->name));
        addrs.push_back(flutter::EncodableValue(p->address));
      }
    }
    flutter::EncodableMap ev;
    ev[flutter::EncodableValue("event")] = flutter::EncodableValue(kind);
    ev[flutter::EncodableValue("name")] = flutter::EncodableValue(name);
    ev[flutter::EncodableValue("address")] = flutter::EncodableValue(addr);
    ev[flutter::EncodableValue("groupNames")] = flutter::EncodableValue(std::move(names));
    ev[flutter::EncodableValue("groupAddresses")] = flutter::EncodableValue(std::move(addrs));
    EmitEvent(std::move(ev));
  }

  bool EnqueueRfcommSend(const std::string& payload) {
    if (shutting_down_.load() || !HasAnyPeer()) return false;
    {
      std::lock_guard<std::mutex> lock(send_mu_);
      if (send_queue_.size() >= 64) {
        send_queue_.pop_front();
      }
      send_queue_.push_back(payload);
    }
    send_cv_.notify_one();
    return true;
  }

  void SendWorkerLoop() {
    while (true) {
      std::string next_payload;
      {
        std::unique_lock<std::mutex> lock(send_mu_);
        send_cv_.wait(lock, [this]() {
          return shutting_down_.load() || !send_queue_.empty();
        });
        if (shutting_down_.load() && send_queue_.empty()) break;
        next_payload = std::move(send_queue_.front());
        send_queue_.pop_front();
      }
      if (!shutting_down_.load()) {
        SendRfcommLine(next_payload);
      }
    }
  }

  bool SendRfcommLine(const std::string& payload) {
    std::vector<std::shared_ptr<PeerConn>> snapshot;
    {
      std::lock_guard<std::mutex> lock(peers_mu_);
      snapshot = peers_;
    }
    if (snapshot.empty()) return false;

    std::string line = payload;
    for (char& c : line) {
      if (c == '\n' || c == '\r') c = ' ';
    }
    line.push_back('\n');

    bool sent_any = false;
    for (auto& p : snapshot) {
      if (!p->alive.load() || p->sock == INVALID_SOCKET) continue;
      bool ok = true;
      {
        std::lock_guard<std::mutex> wlock(p->write_mu);
        size_t offset = 0;
        while (offset < line.size()) {
          int n = ::send(p->sock, line.data() + offset,
                         static_cast<int>(line.size() - offset), 0);
          if (n <= 0) {
            ok = false;
            break;
          }
          offset += static_cast<size_t>(n);
        }
      }
      if (ok) {
        sent_any = true;
      } else {
        RemovePeer(p);
      }
    }
    return sent_any;
  }

  // ================= WINMM VOICE CAPTURE & PLAYBACK (8KHZ MONO PCM16) =================

  bool StartBtVoiceCapture(const std::string& sender) {
    if (voice_capturing_.load()) return true;
    if (!HasAnyPeer()) return false;

    HANDLE ev = ::CreateEventW(nullptr, FALSE, FALSE, nullptr);
    if (!ev) return false;

    WAVEFORMATEX wfx = {};
    wfx.wFormatTag = WAVE_FORMAT_PCM;
    wfx.nChannels = kVoiceChannels;
    wfx.nSamplesPerSec = kVoiceSampleRate;
    wfx.wBitsPerSample = kVoiceBitsPerSample;
    wfx.nBlockAlign = static_cast<WORD>((wfx.nChannels * wfx.wBitsPerSample) / 8);
    wfx.nAvgBytesPerSec = wfx.nSamplesPerSec * wfx.nBlockAlign;

    HWAVEIN hwi = nullptr;
    if (::waveInOpen(&hwi, WAVE_MAPPER, &wfx, reinterpret_cast<DWORD_PTR>(ev),
                     0, CALLBACK_EVENT) != MMSYSERR_NOERROR) {
      ::CloseHandle(ev);
      return false;
    }

    voice_in_handle_ = hwi;
    voice_in_event_ = ev;
    voice_sender_ = EscapeJsonString(sender.substr(0, 16));
    voice_capturing_ = true;
    voice_in_thread_ = std::thread([this]() { VoiceCaptureLoop(); });
    return true;
  }

  void VoiceCaptureLoop() {
    std::vector<std::vector<char>> buffers(kVoiceCaptureBufCount,
                                           std::vector<char>(kVoiceFrameBytes));
    std::vector<WAVEHDR> hdrs(kVoiceCaptureBufCount);
    for (int i = 0; i < kVoiceCaptureBufCount; ++i) {
      std::memset(&hdrs[i], 0, sizeof(WAVEHDR));
      hdrs[i].lpData = buffers[i].data();
      hdrs[i].dwBufferLength = kVoiceFrameBytes;
      ::waveInPrepareHeader(voice_in_handle_, &hdrs[i], sizeof(WAVEHDR));
      ::waveInAddBuffer(voice_in_handle_, &hdrs[i], sizeof(WAVEHDR));
    }
    ::waveInStart(voice_in_handle_);

    while (voice_capturing_.load() && HasAnyPeer() && !shutting_down_.load()) {
      ::WaitForSingleObject(voice_in_event_, 120);
      for (int i = 0; i < kVoiceCaptureBufCount; ++i) {
        if ((hdrs[i].dwFlags & WHDR_DONE) == 0) continue;
        if (hdrs[i].dwBytesRecorded > 0 && voice_capturing_.load()) {
          std::string b64 = Base64Encode(
              reinterpret_cast<const uint8_t*>(hdrs[i].lpData),
              hdrs[i].dwBytesRecorded);
          std::string pkt = "{\"n\":\"" + voice_sender_ + "\",\"tp\":\"aud\",\"d\":\"" + b64 + "\"}";
          if (!SendRfcommLine(pkt)) {
            voice_capturing_ = false;
            break;
          }
        }
        if (voice_capturing_.load()) {
          ::waveInUnprepareHeader(voice_in_handle_, &hdrs[i], sizeof(WAVEHDR));
          hdrs[i].dwFlags = 0;
          hdrs[i].dwBytesRecorded = 0;
          ::waveInPrepareHeader(voice_in_handle_, &hdrs[i], sizeof(WAVEHDR));
          ::waveInAddBuffer(voice_in_handle_, &hdrs[i], sizeof(WAVEHDR));
        }
      }
    }

    ::waveInReset(voice_in_handle_);
    for (int i = 0; i < kVoiceCaptureBufCount; ++i) {
      if (hdrs[i].dwFlags & WHDR_PREPARED) {
        ::waveInUnprepareHeader(voice_in_handle_, &hdrs[i], sizeof(WAVEHDR));
      }
    }
    ::waveInClose(voice_in_handle_);
    voice_in_handle_ = nullptr;
    if (voice_in_event_) {
      ::CloseHandle(voice_in_event_);
      voice_in_event_ = nullptr;
    }
  }

  void StopBtVoiceCapture() {
    voice_capturing_ = false;
    if (voice_in_event_) {
      ::SetEvent(voice_in_event_);
    }
    if (voice_in_thread_.joinable() &&
        voice_in_thread_.get_id() != std::this_thread::get_id()) {
      voice_in_thread_.join();
    }
  }

  struct OutSlot {
    WAVEHDR hdr = {};
    std::vector<char> data;
    bool in_use = false;
  };

  void PlayVoicePcm(const uint8_t* pcm, size_t len) {
    if (!pcm || len == 0) return;
    std::lock_guard<std::mutex> lock(voice_out_mu_);
    if (!voice_out_handle_) {
      WAVEFORMATEX wfx = {};
      wfx.wFormatTag = WAVE_FORMAT_PCM;
      wfx.nChannels = kVoiceChannels;
      wfx.nSamplesPerSec = kVoiceSampleRate;
      wfx.wBitsPerSample = kVoiceBitsPerSample;
      wfx.nBlockAlign = static_cast<WORD>((wfx.nChannels * wfx.wBitsPerSample) / 8);
      wfx.nAvgBytesPerSec = wfx.nSamplesPerSec * wfx.nBlockAlign;
      if (::waveOutOpen(&voice_out_handle_, WAVE_MAPPER, &wfx, 0, 0, CALLBACK_NULL) !=
          MMSYSERR_NOERROR) {
        voice_out_handle_ = nullptr;
        return;
      }
      out_slots_.resize(kVoiceOutPoolCount);
    }

    for (auto& slot : out_slots_) {
      if (slot.in_use && (slot.hdr.dwFlags & WHDR_DONE)) {
        ::waveOutUnprepareHeader(voice_out_handle_, &slot.hdr, sizeof(WAVEHDR));
        slot.in_use = false;
      }
    }

    OutSlot* free_slot = nullptr;
    for (auto& slot : out_slots_) {
      if (!slot.in_use) {
        free_slot = &slot;
        break;
      }
    }
    if (!free_slot) return;

    free_slot->data.assign(reinterpret_cast<const char*>(pcm),
                           reinterpret_cast<const char*>(pcm) + len);
    std::memset(&free_slot->hdr, 0, sizeof(WAVEHDR));
    free_slot->hdr.lpData = free_slot->data.data();
    free_slot->hdr.dwBufferLength = static_cast<DWORD>(len);
    if (::waveOutPrepareHeader(voice_out_handle_, &free_slot->hdr, sizeof(WAVEHDR)) ==
        MMSYSERR_NOERROR) {
      free_slot->in_use = true;
      ::waveOutWrite(voice_out_handle_, &free_slot->hdr, sizeof(WAVEHDR));
    }
  }

  void StopBtAudioPlayer() {
    std::lock_guard<std::mutex> lock(voice_out_mu_);
    if (!voice_out_handle_) return;
    ::waveOutReset(voice_out_handle_);
    for (auto& slot : out_slots_) {
      if (slot.in_use) {
        ::waveOutUnprepareHeader(voice_out_handle_, &slot.hdr, sizeof(WAVEHDR));
        slot.in_use = false;
      }
    }
    ::waveOutClose(voice_out_handle_);
    voice_out_handle_ = nullptr;
  }

  HWND hwnd_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> system_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> sos_channel_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> events_channel_;
  std::mutex sink_mu_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> event_sink_;

  std::mutex ui_mu_;
  std::deque<std::function<void()>> ui_tasks_;

  std::atomic<bool> shutting_down_{false};
  bool wsa_initialized_ = false;

  std::atomic<bool> siren_playing_{false};
  std::vector<uint8_t> siren_wav_;

  std::mutex loc_mu_;
  bool has_cached_loc_ = false;
  double cached_lat_ = 0.0;
  double cached_lng_ = 0.0;
  std::thread loc_thread_;

  std::atomic<bool> mesh_active_{false};
  std::atomic<bool> wanted_mesh_{false};
  std::atomic<bool> auto_group_{false};
  std::atomic<bool> last_radio_ready_{false};
  std::atomic<bool> scanning_{false};
  std::atomic<SOCKET> listen_sock_{INVALID_SOCKET};
  std::thread accept_thread_;
  std::thread scan_thread_;
  std::thread bt_watch_thread_;

  std::mutex cache_mu_;
  std::map<std::string, ULONG> known_ports_;
  std::map<std::string, std::string> known_names_;
  std::map<std::string, int> miss_counts_;

  std::mutex peers_mu_;
  std::vector<std::shared_ptr<PeerConn>> peers_;

  std::mutex send_mu_;
  std::condition_variable send_cv_;
  std::deque<std::string> send_queue_;
  std::thread send_thread_;

  std::atomic<bool> voice_capturing_{false};
  HWAVEIN voice_in_handle_ = nullptr;
  HANDLE voice_in_event_ = nullptr;
  std::string voice_sender_;
  std::thread voice_in_thread_;

  std::mutex voice_out_mu_;
  HWAVEOUT voice_out_handle_ = nullptr;
  std::vector<OutSlot> out_slots_;
};

std::unique_ptr<SosWindowsController> g_sos_controller;

}  // namespace

void RegisterSosWindowsChannels(flutter::BinaryMessenger* messenger, HWND hwnd) {
  g_sos_controller = std::make_unique<SosWindowsController>(messenger, hwnd);
}

void ProcessSosUiDispatch() {
  if (g_sos_controller) {
    g_sos_controller->ProcessUiDispatch();
  }
}

void ShutdownSosWindowsChannels() {
  if (g_sos_controller) {
    g_sos_controller->Shutdown();
    g_sos_controller.reset();
  }
}
