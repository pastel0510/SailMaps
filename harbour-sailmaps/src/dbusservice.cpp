#include "dbusservice.h"

#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusError>
#include <QDBusMessage>

AppService::AppService(QObject *parent, const QDBusConnection &bus)
    : QObject(parent)
    , m_bus(bus)
{}

bool AppService::registerOrForward(const QStringList &args, bool deliverLocally)
{
    QDBusConnection bus = m_bus;
    if (!bus.isConnected()) {
        // No session bus (tests, odd environments): behave as the only
        // instance and deliver the arguments locally.
        m_registered = false;
        if (deliverLocally)
            for (const QString &a : args)
                openUrl(a);
        return true;
    }

    if (bus.registerService(serviceName())) {
        bus.registerObject(objectPath(),
                           this,
                           QDBusConnection::ExportScriptableSlots
                               | QDBusConnection::ExportScriptableSignals);
        m_registered = true;
        if (deliverLocally)
            for (const QString &a : args)
                openUrl(a);
        return true;
    }

    // Not ours. Only if another SailMaps really owns the name, hand over and
    // let main() exit. Otherwise (Sailjail or the bus refused the name) carry
    // on as the only instance, without the D-Bus service: exiting here would
    // look like a crash on opening.
    QDBusConnectionInterface *iface = bus.interface();
    if (!iface || !iface->isServiceRegistered(serviceName()).value()) {
        qWarning("SailMaps: could not register D-Bus name %s: %s; running without it",
                 qPrintable(serviceName()),
                 qPrintable(bus.lastError().message()));
        m_registered = false;
        if (deliverLocally)
            for (const QString &a : args)
                openUrl(a);
        return true;
    }
    for (const QString &a : args) {
        QDBusMessage msg = QDBusMessage::createMethodCall(serviceName(),
                                                          objectPath(),
                                                          interfaceName(),
                                                          QStringLiteral("openUrl"));
        msg << a;
        bus.call(msg, QDBus::BlockWithGui, 2000);
    }
    if (args.isEmpty()) {
        QDBusMessage msg = QDBusMessage::createMethodCall(serviceName(),
                                                          objectPath(),
                                                          interfaceName(),
                                                          QStringLiteral("raise"));
        bus.call(msg, QDBus::BlockWithGui, 2000);
    }
    return false;
}

void AppService::openPage(const QString &page, const QString &arg)
{
    emit pageRequested(page, arg);
}

void AppService::openUrl(const QString &url)
{
    if (!url.isEmpty())
        emit urlRequested(url);
}

void AppService::raise()
{
    emit raiseRequested();
}
