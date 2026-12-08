TEMPLATE = app
TARGET = settings_tests
QT = core gui qml quick dbus testlib
CONFIG += c++20 release warn_on testcase no_testcase_installs
INCLUDEPATH += ../src
HEADERS += ../src/app.h ../src/apps.h ../src/bluetooth.h ../src/desktop.h ../src/displays.h ../src/hypr.h ../src/input.h ../src/network.h \
           ../src/power.h ../src/section.h ../src/sound.h ../src/system.h ../src/theme.h
SOURCES += settings_tests.cpp ../src/app.cpp ../src/apps.cpp ../src/bluetooth.cpp ../src/desktop.cpp ../src/displays.cpp ../src/hypr.cpp \
           ../src/input.cpp ../src/network.cpp ../src/power.cpp ../src/section.cpp ../src/sound.cpp ../src/system.cpp ../src/theme.cpp
RESOURCES += ../src/resources.qrc
