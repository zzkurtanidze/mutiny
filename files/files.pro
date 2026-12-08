TEMPLATE = app
TARGET = files
QT = core gui qml quick multimedia dbus network
CONFIG += c++20 release warn_on
INCLUDEPATH += src
HEADERS += src/files.h src/theme.h src/service.h src/portal.h src/render.h
SOURCES += src/main.cpp src/files.cpp src/render.cpp src/theme.cpp
RESOURCES += src/resources.qrc
