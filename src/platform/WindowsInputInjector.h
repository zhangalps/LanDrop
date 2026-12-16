#pragma once

#include "core/remote/RemoteProtocol.h"

#include <QRect>

namespace landrop {

/// Injects mouse, wheel, keyboard, and Unicode text events on a controlled Windows host.
class WindowsInputInjector
{
public:
    static void inject(const RemoteInputEventData &ev, const QRect &targetPhysicalRect);
};

} // namespace landrop
