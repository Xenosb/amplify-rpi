# Build only the parts of qtdeclarative that Amp uses.
#
# Amp's QML (amp-ui/qml and the Amplify repo's shared/qml) imports only
# QtQuick, QtQuick.Controls.Basic, QtQuick.Controls.impl and
# QtQuick.Layouts. By default qtdeclarative also builds and ships every
# Controls style, StyleKit, Quick Dialogs and the QML debugging plugins -
# about 30MB of the image (measured on the raspberrypi3-64 build):
#
#   Controls styles Fusion/Imagine/Material/Universal/FluentWinUI3  19.1MB
#   StyleKit (labs)                                                   4.6MB
#   Quick Dialogs                                                     4.2MB
#   QML debugger/profiler plugins                                     1.6MB
#
# If Amp's QML starts importing one of these (e.g. QtQuick.Dialogs or a
# Controls style other than Basic), re-enable the matching feature here.
# Feature names are from qtdeclarative's configure.cmake files (Qt 6.12).
#
# Target only: the native/host build provides tools (qmlcachegen etc.) and
# is left untouched so it keeps sharing cached results.
EXTRA_OECMAKE:append:class-target = " \
    -DFEATURE_quickcontrols2_fusion=OFF \
    -DFEATURE_quickcontrols2_imagine=OFF \
    -DFEATURE_quickcontrols2_material=OFF \
    -DFEATURE_quickcontrols2_universal=OFF \
    -DFEATURE_quickcontrols2_fluentwinui3=OFF \
    -DFEATURE_quickcontrols2_stylekit=OFF \
    -DFEATURE_quick_dialogs=OFF \
    -DFEATURE_qml_debug=OFF \
"
