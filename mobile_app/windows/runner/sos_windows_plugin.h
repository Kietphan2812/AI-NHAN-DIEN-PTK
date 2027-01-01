#ifndef RUNNER_SOS_WINDOWS_PLUGIN_H_
#define RUNNER_SOS_WINDOWS_PLUGIN_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

constexpr UINT kMsgSosDispatchUi = WM_APP + 142;

void RegisterSosWindowsChannels(flutter::BinaryMessenger* messenger, HWND hwnd);
void ProcessSosUiDispatch();
void ShutdownSosWindowsChannels();

#endif  // RUNNER_SOS_WINDOWS_PLUGIN_H_
