/* Desktop stand-in for the Sailfish SDK's <sailfishapp.h>, so the real
 * src/harbour-sailmaps.cpp can be compiled and its wiring type-checked without
 * the SDK. Signatures match libsailfishapp's public API. */
#ifndef SAILFISHAPP_STUB_H
#define SAILFISHAPP_STUB_H
#include <QGuiApplication>
#include <QQuickView>
#include <QUrl>
#include <QString>
namespace SailfishApp {
    inline QGuiApplication *application(int &argc, char **argv) {
        return new QGuiApplication(argc, argv);
    }
    inline QQuickView *createView() { return new QQuickView; }
    inline QUrl pathTo(const QString &filename) {
        return QUrl::fromLocalFile(QStringLiteral("/usr/share/harbour-sailmaps/") + filename);
    }
    inline QUrl pathToMainQml() {
        return QUrl(QStringLiteral("qrc:///qml/harbour-sailmaps.qml"));
    }
}
#endif
