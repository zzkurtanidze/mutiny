TEMPLATE = app
TARGET = files_tests
QT = core gui qml quick multimedia testlib
CONFIG += c++20 testcase no_testcase_installs
INCLUDEPATH += ../src
HEADERS += ../src/files.h ../src/theme.h ../src/render.h
SOURCES += files_tests.cpp ../src/files.cpp ../src/render.cpp ../src/theme.cpp
RESOURCES += ../src/resources.qrc
