// Disposable-VM fixture. Windows creates the destination file through its public
// COM API; acceptance never fabricates the bytes that the product reads.
#include <propkey.h>
#include <propvarutil.h>
#include <wrl/client.h>
#include <cstring>
#pragma comment(lib, "propsys.lib")

static LRESULT CALLBACK JumpWindow(HWND window, UINT message, WPARAM wParam, LPARAM lParam)
{
    if (message == WM_DESTROY) { PostQuitMessage(0); return 0; }
    if (message == WM_TIMER) { DestroyWindow(window); return 0; }
    return DefWindowProcW(window, message, wParam, lParam);
}

static HRESULT SetStringProperty(IPropertyStore* store, REFPROPERTYKEY key, PCWSTR text)
{
    PROPVARIANT value{};
    auto hr = InitPropVariantFromString(text, &value);
    if (SUCCEEDED(hr)) { hr = store->SetValue(key, value); }
    PropVariantClear(&value);
    return SUCCEEDED(hr) ? store->Commit() : hr;
}

static int JumpListFixture(PCWSTR logPath, PCWSTR receipt, PCWSTR appId)
{
    using Microsoft::WRL::ComPtr;
    const auto file = CreateFileW(logPath, GENERIC_WRITE, FILE_SHARE_READ, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) { return 3; }
    const auto init = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    HRESULT hr = init;
    {
        ComPtr<ICustomDestinationList> list;
        ComPtr<IObjectArray> removed;
        ComPtr<IObjectCollection> entries;
        ComPtr<IShellLinkW> link;
        ComPtr<IPropertyStore> properties;
        UINT slots = 0;
        wchar_t self[32768]{};
        if (SUCCEEDED(hr) && GetModuleFileNameW(nullptr, self, ARRAYSIZE(self)) == 0) { hr = HRESULT_FROM_WIN32(GetLastError()); }
        if (SUCCEEDED(hr)) { hr = SetCurrentProcessExplicitAppUserModelID(appId); }
        if (SUCCEEDED(hr)) { hr = CoCreateInstance(CLSID_DestinationList, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&list)); }
        if (SUCCEEDED(hr)) { hr = list->SetAppID(appId); }
        if (SUCCEEDED(hr)) { hr = list->BeginList(&slots, IID_PPV_ARGS(&removed)); }
        if (SUCCEEDED(hr)) { hr = CoCreateInstance(CLSID_EnumerableObjectCollection, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&entries)); }
        if (SUCCEEDED(hr)) { hr = CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&link)); }
        if (SUCCEEDED(hr)) { hr = link->SetPath(self); }
        const auto args = std::wstring(L"--jump-activated \"") + receipt + L"\"";
        if (SUCCEEDED(hr)) { hr = link->SetArguments(args.c_str()); }
        if (SUCCEEDED(hr)) { hr = link->SetIconLocation(self, 0); }
        if (SUCCEEDED(hr)) { hr = link->SetDescription(L"WM-ACC jump-list launch"); }
        if (SUCCEEDED(hr)) { hr = link.As(&properties); }
        if (SUCCEEDED(hr)) { hr = SetStringProperty(properties.Get(), PKEY_Title, L"WM-ACC jump-list launch"); }
        if (SUCCEEDED(hr)) { hr = entries->AddObject(link.Get()); }
        if (SUCCEEDED(hr)) { hr = list->AddUserTasks(entries.Get()); }
        // A separate custom category exercises the other source the readable
        // subset promises. Its launch has a distinct, fresh receipt.
        ComPtr<IObjectCollection> category;
        ComPtr<IShellLinkW> destination;
        ComPtr<IPropertyStore> destinationProperties;
        if (SUCCEEDED(hr)) { hr = CoCreateInstance(CLSID_EnumerableObjectCollection, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&category)); }
        if (SUCCEEDED(hr)) { hr = CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&destination)); }
        const auto categoryArgs = std::wstring(L"--jump-activated \"") + receipt + L".category\"";
        if (SUCCEEDED(hr)) { hr = destination->SetPath(self); }
        if (SUCCEEDED(hr)) { hr = destination->SetArguments(categoryArgs.c_str()); }
        if (SUCCEEDED(hr)) { hr = destination->SetIconLocation(self, 0); }
        if (SUCCEEDED(hr)) { hr = destination->SetDescription(L"WM-ACC custom destination"); }
        if (SUCCEEDED(hr)) { hr = destination.As(&destinationProperties); }
        if (SUCCEEDED(hr)) { hr = SetStringProperty(destinationProperties.Get(), PKEY_Title, L"WM-ACC custom destination"); }
        if (SUCCEEDED(hr)) { hr = category->AddObject(destination.Get()); }
        if (SUCCEEDED(hr)) { hr = list->AppendCategory(L"WM-ACC custom category", category.Get()); }
        if (SUCCEEDED(hr)) { hr = list->CommitList(); }
        if (SUCCEEDED(hr))
        {
            const auto instance = GetModuleHandleW(nullptr);
            WNDCLASSW cls{};
            cls.lpfnWndProc = JumpWindow; cls.hInstance = instance;
            cls.lpszClassName = L"SubZeroDev.JumpListProbe";
            RegisterClassW(&cls);
            const auto window = CreateWindowW(cls.lpszClassName, L"WM-ACC-JUMPLIST", WS_OVERLAPPEDWINDOW,
                160, 120, 520, 340, nullptr, nullptr, instance, nullptr);
            ComPtr<IPropertyStore> windowProperties;
            hr = window ? SHGetPropertyStoreForWindow(window, IID_PPV_ARGS(&windowProperties)) : HRESULT_FROM_WIN32(GetLastError());
            if (SUCCEEDED(hr)) { hr = SetStringProperty(windowProperties.Get(), PKEY_AppUserModel_ID, appId); }
            char text[512]{};
            sprintf_s(text, "native-jump-list commit=0x0 window-identity=0x%08lX pid=%lu hwnd=%p appId=%ls\r\n", static_cast<ULONG>(hr), GetCurrentProcessId(), window, appId);
            DWORD written = 0;
            if (!WriteFile(file, text, static_cast<DWORD>(strlen(text)), &written, nullptr)) { hr = HRESULT_FROM_WIN32(GetLastError()); }
            if (SUCCEEDED(hr))
            {
                ShowWindow(window, SW_SHOWNORMAL);
                SetTimer(window, 1, 120000, nullptr);
                MSG message{};
                while (GetMessageW(&message, nullptr, 0, 0) > 0) { TranslateMessage(&message); DispatchMessageW(&message); }
            }
            if (IsWindow(window)) { DestroyWindow(window); }
        }
        if (FAILED(hr))
        {
            char text[80]{};
            sprintf_s(text, "native-jump-list failed=0x%08lX\r\n", static_cast<ULONG>(hr));
            DWORD written = 0;
            WriteFile(file, text, static_cast<DWORD>(strlen(text)), &written, nullptr);
        }
        if (list) { list->DeleteList(appId); }
    }
    if (SUCCEEDED(init)) { CoUninitialize(); }
    CloseHandle(file);
    return SUCCEEDED(hr) ? 0 : 12;
}

static int JumpActivated(PCWSTR path)
{
    const auto file = CreateFileW(path, GENERIC_WRITE, FILE_SHARE_READ, nullptr, CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
    if (file == INVALID_HANDLE_VALUE) { return 3; }
    DWORD written = 0;
    const char message[] = "native jump-list entry launched\r\n";
    const auto ok = WriteFile(file, message, sizeof(message) - 1, &written, nullptr);
    CloseHandle(file);
    return ok && written == sizeof(message) - 1 ? 0 : 4;
}
