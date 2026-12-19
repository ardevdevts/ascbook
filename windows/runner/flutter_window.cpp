#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <windows.h>

#include <algorithm>
#include <atomic>
#include <functional>
#include <optional>
#include <set>

#include "flutter/generated_plugin_registrant.h"
#include "utils.h"

class ImportDropTarget : public IDropTarget {
 public:
  using DragCallback = std::function<void(bool)>;
  using DropCallback = std::function<void(std::vector<std::string>)>;

  ImportDropTarget(DragCallback on_drag, DropCallback on_drop)
      : on_drag_(std::move(on_drag)), on_drop_(std::move(on_drop)) {}

  HRESULT STDMETHODCALLTYPE QueryInterface(REFIID riid, void** object) override {
    if (riid == IID_IUnknown || riid == IID_IDropTarget) {
      *object = static_cast<IDropTarget*>(this);
      AddRef();
      return S_OK;
    }
    *object = nullptr;
    return E_NOINTERFACE;
  }

  ULONG STDMETHODCALLTYPE AddRef() override { return ++ref_count_; }

  ULONG STDMETHODCALLTYPE Release() override { return --ref_count_; }

  HRESULT STDMETHODCALLTYPE DragEnter(IDataObject* data,
                                      DWORD /*key_state*/,
                                      POINTL /*point*/,
                                      DWORD* effect) override {
    const bool has_files =
        data != nullptr &&
        data->QueryGetData(&file_descriptor_) == S_OK;
    if (has_files) on_drag_(true);
    *effect = has_files ? DROPEFFECT_COPY : DROPEFFECT_NONE;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragOver(DWORD /*key_state*/,
                                     POINTL /*point*/,
                                     DWORD* effect) override {
    *effect = DROPEFFECT_COPY;
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE DragLeave() override {
    on_drag_(false);
    return S_OK;
  }

  HRESULT STDMETHODCALLTYPE Drop(IDataObject* data,
                                DWORD /*key_state*/,
                                POINTL /*point*/,
                                DWORD* effect) override {
    on_drag_(false);
    *effect = DROPEFFECT_NONE;
    if (data == nullptr) return S_OK;
    FORMATETC format = file_descriptor_;
    STGMEDIUM medium;
    if (data->GetData(&format, &medium) != S_OK) return S_OK;
    HDROP drop = static_cast<HDROP>(GlobalLock(medium.hGlobal));
    if (drop != nullptr) {
      const UINT count = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
      std::vector<std::string> paths;
      for (UINT i = 0; i < count; i++) {
        const UINT length = DragQueryFileW(drop, i, nullptr, 0);
        std::wstring wide(length + 1, L'\0');
        if (DragQueryFileW(drop, i, wide.data(), length + 1) > 0) {
          wide.resize(length);
          paths.push_back(Utf8FromUtf16(wide.c_str()));
        }
      }
      GlobalUnlock(medium.hGlobal);
      if (!paths.empty()) {
        *effect = DROPEFFECT_COPY;
        on_drop_(std::move(paths));
      }
    }
    ReleaseStgMedium(&medium);
    return S_OK;
  }

 private:
  std::atomic<ULONG> ref_count_{1};
  DragCallback on_drag_;
  DropCallback on_drop_;
  FORMATETC file_descriptor_{CF_HDROP, nullptr, DVASPECT_CONTENT, -1,
                             TYMED_HGLOBAL};
};

namespace {

bool IsTextImportExtension(const std::string& extension) {
  static const std::set<std::string> kTextExtensions = {
      ".txt",  ".text", ".md",   ".markdown", ".mdown", ".mkd",  ".mdx",
      ".rst",  ".adoc", ".org",  ".log",      ".csv",   ".tsv",  ".json",
      ".xml",  ".yaml", ".yml",  ".toml",     ".ini",   ".cfg",  ".conf",
      ".properties", ".srt", ".vtt"};
  return kTextExtensions.count(extension) > 0;
}

bool IsSupportedImportPath(const std::string& path) {
  const size_t dot = path.find_last_of('.');
  if (dot == std::string::npos) return false;
  std::string extension = path.substr(dot);
  std::transform(extension.begin(), extension.end(), extension.begin(),
                 [](unsigned char c) { return static_cast<char>(tolower(c)); });
  return extension == ".epub" || extension == ".pdf" ||
         IsTextImportExtension(extension);
}

std::vector<std::string> CommandLineImports() {
  std::vector<std::string> paths;
  int argc = 0;
  LPWSTR* argv = CommandLineToArgvW(GetCommandLineW(), &argc);
  if (argv == nullptr) return paths;
  for (int i = 1; i < argc; i++) {
    std::wstring arg(argv[i]);
    if (arg.empty() || arg[0] == L'-') continue;
    const std::string path = Utf8FromUtf16(arg.c_str());
    if (IsSupportedImportPath(path)) paths.push_back(path);
  }
  LocalFree(argv);
  return paths;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  power_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "ascbook/power",
          &flutter::StandardMethodCodec::GetInstance());
  power_channel_->SetMethodCallHandler(
      [](const flutter::MethodCall<flutter::EncodableValue>& call,
         std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
             result) {
        if (call.method_name() != "setKeepAwake") {
          result->NotImplemented();
          return;
        }
        const bool* enabled = std::get_if<bool>(call.arguments());
        if (enabled == nullptr) {
          result->Error("bad_args", "Expected a boolean.");
          return;
        }
        SetThreadExecutionState(
            *enabled ? (ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED)
                     : ES_CONTINUOUS);
        result->Success();
      });

  pending_imports_ = CommandLineImports();
  import_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "ascbook/import",
          &flutter::StandardMethodCodec::GetInstance());
  import_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() != "takePendingFiles") {
          result->NotImplemented();
          return;
        }
        flutter::EncodableList files;
        for (const auto& path : pending_imports_) {
          files.push_back(flutter::EncodableValue(path));
        }
        pending_imports_.clear();
        result->Success(flutter::EncodableValue(files));
      });

  auto* channel = import_channel_.get();
  drop_target_ = std::make_unique<ImportDropTarget>(
      [channel](bool dragging) {
        if (channel == nullptr) return;
        channel->InvokeMethod(dragging ? "dragEnter" : "dragLeave", nullptr);
      },
      [channel](std::vector<std::string> paths) {
        if (channel == nullptr) return;
        flutter::EncodableList files;
        for (const auto& path : paths) {
          files.push_back(flutter::EncodableValue(path));
        }
        channel->InvokeMethod(
            "filesDropped",
            std::make_unique<flutter::EncodableValue>(files));
      });
  if (RegisterDragDrop(GetHandle(), drop_target_.get()) != S_OK) {
    drop_target_.reset();
  }

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  SetThreadExecutionState(ES_CONTINUOUS);
  if (drop_target_) {
    RevokeDragDrop(GetHandle());
    drop_target_.reset();
  }
  power_channel_.reset();
  import_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
