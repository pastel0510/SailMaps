/*
 * SailMaps — the app's D-Bus service.
 *
 * One object, three jobs:
 *   1. Single instance. main() calls registerOrForward(args); if another
 *      SailMaps already owns the name, the arguments (a geo: URI or a GPX file
 *      path) are forwarded to it and this process exits.
 *   2. Deep links. Notifications carry a remote action that calls openPage()
 *      here; the D-Bus service file lets the bus start the app if needed.
 * *   3. geo: links and GPX files handed over by other apps via the
 *      MimeType entries in the desktop file arrive as argv and reach QML
 *      through urlRequested().
 *
 * The name is the one Sailjail grants from the desktop file's
 * OrganizationName + ApplicationName (see appinfo.h).
 */
#ifndef SAILMAPS_DBUSSERVICE_H
#define SAILMAPS_DBUSSERVICE_H

#include <QDBusConnection>
#include <QObject>
#include <QString>
#include <QStringList>

#include "appinfo.h"

class AppService : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", SAILMAPS_DBUS_IFACE)
    Q_PROPERTY(QString serviceName READ serviceName CONSTANT)
    Q_PROPERTY(QString objectPath READ objectPath CONSTANT)
    Q_PROPERTY(QString interfaceName READ interfaceName CONSTANT)
    Q_PROPERTY(bool registered READ isRegistered CONSTANT)
public:
    /*! \a bus defaults to the session bus; tests pass a second connection to
     *  stand in for a second process (the bus judges ownership per connection). */
    explicit AppService(QObject *parent = nullptr,
                        const QDBusConnection &bus = QDBusConnection::sessionBus());

    QString serviceName() const { return QStringLiteral(SAILMAPS_DBUS_SERVICE); }
    QString objectPath() const { return QStringLiteral(SAILMAPS_DBUS_PATH); }
    QString interfaceName() const { return QStringLiteral(SAILMAPS_DBUS_IFACE); }
    bool isRegistered() const { return m_registered; }

    /*!
     * Try to own the service name. Returns true when this process is now
     * the running instance. Returns false when another instance already
     * owns it, after forwarding every argument to it as openUrl().
     */
    bool registerOrForward(const QStringList &args, bool deliverLocally = true);

public Q_SLOTS:
    /* Exported over D-Bus. */
    Q_SCRIPTABLE void openPage(const QString &page, const QString &arg);
    Q_SCRIPTABLE void openUrl(const QString &url);
    Q_SCRIPTABLE void raise();

Q_SIGNALS:
    void pageRequested(const QString &page, const QString &arg);
    void urlRequested(const QString &url);
    void raiseRequested();

private:
    QDBusConnection m_bus;
    bool m_registered = false;
};

#endif // SAILMAPS_DBUSSERVICE_H
