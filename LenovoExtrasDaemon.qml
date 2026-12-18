pragma ComponentBehavior: Bound

import QtQuick
import qs.Modules.Plugins

// Invisible daemon surface. Hardware is controlled by the Settings page
// through lenovo-extras-ctl; this surface keeps the plugin loadable as an
// independent Dux plugin and is the future home for background events such as
// keyboard hotplug notifications or torch safety timers.
PluginComponent {
    id: root

    property var popoutService: null
}
