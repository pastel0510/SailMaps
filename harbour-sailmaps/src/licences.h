/*
 * SailMaps — the licences of what this build ships, for the Licences page.
 *
 * The list depends on the build: the CoMaps core (CONFIG+=comaps) and the
 * built-in voices (CONFIG+=voices) bring their own components, whose licence
 * files are installed with the app:
 *
 *   <share>/LICENSE                          SailMaps (MIT)
 *   <share>/comaps/COMAPS-LICENSE, COMAPS-NOTICE, copyright.html
 *   <share>/licenses/components.tsv + *      voices (tools/voices/components.txt)
 *
 * text() reads only files under <share>, the app's own install directory.
 */
#ifndef SAILMAPS_LICENCES_H
#define SAILMAPS_LICENCES_H

#include <QObject>
#include <QString>
#include <QVariant>

class Licences : public QObject
{
    Q_OBJECT
    // [{name, licence, role, source, files: [{title, path}]}], SailMaps first.
    Q_PROPERTY(QVariantList components READ components CONSTANT)
    // A GPL component is shipped: the page then says where its source is.
    Q_PROPERTY(bool copyleft READ copyleft CONSTANT)
public:
    explicit Licences(const QString &shareDir, QObject *parent = nullptr);

    QVariantList components() const { return m_components; }
    bool copyleft() const { return m_copyleft; }

    /*! The text of a licence file from components(); HTML comes back as
     *  plain text. Empty for anything outside the app's directory. */
    Q_INVOKABLE QString text(const QString &path) const;

private:
    void add(const QString &name,
             const QString &licence,
             const QString &role,
             const QString &source,
             const QStringList &files);

    QString m_share;
    QVariantList m_components;
    bool m_copyleft = false;
};

#endif // SAILMAPS_LICENCES_H
