#include "pipervoice.h"

#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QSaveFile>

namespace {

const int kMetadataField = 14; // ModelProto.metadata_props
const int kLengthDelimited = 2;

bool readVarint(QFile &f, quint64 *out)
{
    quint64 v = 0;
    for (int shift = 0; shift < 64; shift += 7) {
        char c;
        if (!f.getChar(&c))
            return false;
        v |= quint64(quint8(c) & 0x7f) << shift;
        if (!(quint8(c) & 0x80)) {
            *out = v;
            return true;
        }
    }
    return false;
}

void writeVarint(QByteArray &out, quint64 v)
{
    while (v >= 0x80) {
        out.append(char((v & 0x7f) | 0x80));
        v >>= 7;
    }
    out.append(char(v));
}

void writeBytes(QByteArray &out, int field, const QByteArray &bytes)
{
    writeVarint(out, quint64(field) << 3 | kLengthDelimited);
    writeVarint(out, quint64(bytes.size()));
    out.append(bytes);
}

// StringStringEntryProto { string key = 1; string value = 2; }
bool parseEntry(const QByteArray &b, QString *key, QString *value)
{
    int i = 0;
    while (i < b.size()) {
        quint64 tag = 0;
        for (int shift = 0; i < b.size(); shift += 7) {
            const quint8 c = quint8(b.at(i++));
            tag |= quint64(c & 0x7f) << shift;
            if (!(c & 0x80))
                break;
        }
        if ((tag & 7) != kLengthDelimited)
            return false;
        quint64 len = 0;
        for (int shift = 0; i < b.size(); shift += 7) {
            const quint8 c = quint8(b.at(i++));
            len |= quint64(c & 0x7f) << shift;
            if (!(c & 0x80))
                break;
        }
        if (len > quint64(b.size() - i))
            return false;
        const QString s = QString::fromUtf8(b.constData() + i, int(len));
        i += int(len);
        if ((tag >> 3) == 1)
            *key = s;
        else if ((tag >> 3) == 2)
            *value = s;
    }
    return true;
}

QString fail(QString *error, const QString &message)
{
    if (error)
        *error = message;
    return QString();
}

QJsonObject readConfig(const QString &onnxJson, QString *error)
{
    QFile f(onnxJson);
    if (!f.open(QIODevice::ReadOnly)) {
        fail(error, QStringLiteral("Cannot read %1").arg(onnxJson));
        return QJsonObject();
    }
    QJsonParseError pe;
    const QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &pe);
    if (!doc.isObject())
        fail(error, QStringLiteral("%1: %2").arg(QFileInfo(onnxJson).fileName(), pe.errorString()));
    return doc.object();
}

// English names sherpa-onnx compares against ("English" switches on its
// English text normaliser). Piper's JSON carries the name; this is the
// fallback for voices whose JSON does not.
QString englishName(const QString &code)
{
    static const char *const names[][2] = {
        {"ar", "Arabic"},     {"ca", "Catalan"},       {"cs", "Czech"},      {"cy", "Welsh"},
        {"da", "Danish"},     {"de", "German"},        {"el", "Greek"},      {"en", "English"},
        {"es", "Spanish"},    {"fa", "Persian"},       {"fi", "Finnish"},    {"fr", "French"},
        {"hu", "Hungarian"},  {"is", "Icelandic"},     {"it", "Italian"},    {"ka", "Georgian"},
        {"kk", "Kazakh"},     {"lb", "Luxembourgish"}, {"lv", "Latvian"},    {"nl", "Dutch"},
        {"no", "Norwegian"},  {"pl", "Polish"},        {"pt", "Portuguese"}, {"ro", "Romanian"},
        {"ru", "Russian"},    {"sk", "Slovak"},        {"sl", "Slovenian"},  {"sr", "Serbian"},
        {"sv", "Swedish"},    {"sw", "Swahili"},       {"tr", "Turkish"},    {"uk", "Ukrainian"},
        {"vi", "Vietnamese"}, {"zh", "Chinese"},
    };
    for (const auto &n : names) {
        if (code == QLatin1String(n[0]))
            return QLatin1String(n[1]);
    }
    return code;
}

} // namespace

namespace PiperVoice {

QMap<QString, QString> metadata(const QString &onnx, QString *error)
{
    QMap<QString, QString> out;
    QFile f(onnx);
    if (!f.open(QIODevice::ReadOnly)) {
        fail(error, QStringLiteral("Cannot read %1").arg(onnx));
        return out;
    }
    // Walk the top-level fields only; the graph is skipped, not parsed.
    while (!f.atEnd()) {
        quint64 tag = 0;
        if (!readVarint(f, &tag)) {
            fail(error, QStringLiteral("%1 is not an ONNX model").arg(QFileInfo(onnx).fileName()));
            return QMap<QString, QString>();
        }
        quint64 skip = 0;
        switch (tag & 7) {
        case 0: {
            quint64 ignored;
            if (!readVarint(f, &ignored))
                skip = quint64(-1);
            break;
        }
        case 1: skip = 8; break;
        case 5: skip = 4; break;
        case kLengthDelimited: {
            quint64 len = 0;
            if (!readVarint(f, &len) || len > quint64(f.size() - f.pos())) {
                skip = quint64(-1);
                break;
            }
            if ((tag >> 3) == kMetadataField && len < 1 << 20) {
                QString k, v;
                if (!parseEntry(f.read(qint64(len)), &k, &v)) {
                    skip = quint64(-1);
                    break;
                }
                out.insert(k, v);
            } else {
                skip = len;
            }
            break;
        }
        default: skip = quint64(-1);
        }
        if (skip == quint64(-1) || (skip && !f.seek(f.pos() + qint64(skip)))) {
            fail(error, QStringLiteral("%1 is not an ONNX model").arg(QFileInfo(onnx).fileName()));
            return QMap<QString, QString>();
        }
    }
    if (f.pos() != f.size()) {
        fail(error, QStringLiteral("%1 is truncated").arg(QFileInfo(onnx).fileName()));
        return QMap<QString, QString>();
    }
    return out;
}

QMap<QString, QString> sherpaMetadata(const QString &onnxJson, QString *error)
{
    QMap<QString, QString> m;
    const QJsonObject cfg = readConfig(onnxJson, error);
    if (cfg.isEmpty())
        return m;
    if (cfg.value(QStringLiteral("phoneme_type")).toString() == QLatin1String("pinyin")) {
        fail(error, QStringLiteral("This voice needs a Chinese phonemiser the app does not have"));
        return m;
    }
    QString voice = cfg.value(QStringLiteral("lang_code")).toString();
    if (voice.isEmpty())
        voice = cfg.value(QStringLiteral("espeak"))
                    .toObject()
                    .value(QStringLiteral("voice"))
                    .toString();
    if (voice == QLatin1String("pt-PT"))
        voice = QStringLiteral("pt"); // as sherpa's script does
    const QJsonObject lang = cfg.value(QStringLiteral("language")).toObject();
    QString name = lang.value(QStringLiteral("name_english")).toString();
    if (name.isEmpty()) {
        const QString code = lang.value(QStringLiteral("code")).toString(voice);
        name = englishName(
            code.section(QLatin1Char('_'), 0, 0).section(QLatin1Char('-'), 0, 0).toLower());
    }
    int rate
        = cfg.value(QStringLiteral("audio")).toObject().value(QStringLiteral("sample_rate")).toInt();
    if (rate == 22500)
        rate = 22050; // a known typo in some voices' configs
    if (voice.isEmpty() || rate <= 0) {
        fail(error,
             QStringLiteral("%1 lacks the espeak voice or sample rate")
                 .arg(QFileInfo(onnxJson).fileName()));
        return m;
    }
    m.insert(QStringLiteral("model_type"), QStringLiteral("vits"));
    m.insert(QStringLiteral("comment"), QStringLiteral("piper"));
    m.insert(QStringLiteral("language"), name);
    m.insert(QStringLiteral("voice"), voice);
    m.insert(QStringLiteral("version"), QStringLiteral("1"));
    m.insert(QStringLiteral("has_espeak"), QStringLiteral("1"));
    m.insert(QStringLiteral("n_speakers"),
             QString::number(qMax(1, cfg.value(QStringLiteral("num_speakers")).toInt(1))));
    m.insert(QStringLiteral("sample_rate"), QString::number(rate));
    return m;
}

QString tokensPath(const QString &onnx)
{
    return onnx + QStringLiteral(".tokens.txt");
}

bool isPrepared(const QString &onnx)
{
    return QFileInfo::exists(tokensPath(onnx))
           && metadata(onnx).contains(QStringLiteral("comment"));
}

bool prepare(const QString &onnx, QString *error)
{
    const QString json = onnx + QStringLiteral(".json");
    const QJsonObject cfg = readConfig(json, error);
    if (cfg.isEmpty())
        return false;

    if (!QFileInfo::exists(tokensPath(onnx))) {
        // tokens.txt: "<symbol> <id>" per line, as add_meta_data.py writes it.
        const QJsonObject ids = cfg.value(QStringLiteral("phoneme_id_map")).toObject();
        if (ids.isEmpty()) {
            fail(error, QStringLiteral("%1 has no phoneme_id_map").arg(QFileInfo(json).fileName()));
            return false;
        }
        QByteArray text;
        for (auto it = ids.constBegin(); it != ids.constEnd(); ++it) {
            if (it.key() == QLatin1String("\n"))
                continue;
            const int id = it.value().isArray() ? it.value().toArray().first().toInt()
                                                : it.value().toInt();
            text += it.key().toUtf8() + ' ' + QByteArray::number(id) + '\n';
        }
        QSaveFile out(tokensPath(onnx));
        if (!out.open(QIODevice::WriteOnly) || out.write(text) != text.size() || !out.commit()) {
            fail(error, QStringLiteral("Cannot write %1").arg(tokensPath(onnx)));
            return false;
        }
    }

    QString err;
    const QMap<QString, QString> have = metadata(onnx, &err);
    if (!err.isEmpty()) {
        fail(error, err);
        return false;
    }
    if (have.contains(QStringLiteral("comment")))
        return true; // converted by sherpa already, or by an earlier run
    const QMap<QString, QString> add = sherpaMetadata(json, error);
    if (add.isEmpty())
        return false;
    QByteArray tail;
    for (auto it = add.constBegin(); it != add.constEnd(); ++it) {
        QByteArray entry;
        writeBytes(entry, 1, it.key().toUtf8());
        writeBytes(entry, 2, it.value().toUtf8());
        writeBytes(tail, kMetadataField, entry);
    }
    QFile f(onnx);
    if (!f.open(QIODevice::Append) || f.write(tail) != tail.size() || !f.flush()) {
        fail(error, QStringLiteral("Cannot update %1").arg(QFileInfo(onnx).fileName()));
        return false;
    }
    return true;
}

} // namespace PiperVoice
