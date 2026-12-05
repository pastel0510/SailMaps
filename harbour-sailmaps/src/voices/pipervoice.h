/*
 * SailMaps — making a Piper voice usable by sherpa-onnx.
 *
 * A Piper voice is <name>.onnx plus <name>.onnx.json. sherpa-onnx runs the
 * same model, but it reads what it needs from the ONNX file's metadata
 * (comment=piper, sample_rate, n_speakers, language, voice) and a tokens
 * file, which Piper keeps in the JSON. sherpa's own script
 * (scripts/piper/add_meta_data.py) rewrites the model with the onnx Python
 * package; the app cannot do that, so it relies on protobuf instead:
 *
 *   An ONNX file is one serialized ModelProto. metadata_props is its
 *   repeated field 14. Fields appended to the end of a serialized message
 *   are merged when it is parsed, so appending entries adds metadata
 *   without rewriting the 60 MB model.
 *
 * Plain Qt: no sherpa-onnx needed, so it is tested in every build.
 */
#ifndef SAILMAPS_PIPERVOICE_H
#define SAILMAPS_PIPERVOICE_H

#include <QMap>
#include <QString>

namespace PiperVoice {

/*! The metadata_props of the ONNX model \a onnx. Empty (and \a error set)
 *  if the file cannot be read as a ModelProto. */
QMap<QString, QString> metadata(const QString &onnx, QString *error = nullptr);

/*! What prepare() would add, from the voice's .onnx.json; for tests. */
QMap<QString, QString> sherpaMetadata(const QString &onnxJson, QString *error = nullptr);

/*! Where prepare() writes the tokens: next to the model. */
QString tokensPath(const QString &onnx);

/*! Make \a onnx (with its .onnx.json next to it) ready for sherpa-onnx:
 *  writes tokensPath() and appends the metadata, unless the model has it
 *  already (a voice converted by sherpa, or prepared before). Idempotent.
 *  Piper itself still runs the model afterwards. */
bool prepare(const QString &onnx, QString *error = nullptr);

/*! True if prepare() has run on \a onnx (or it never needed to). */
bool isPrepared(const QString &onnx);

} // namespace PiperVoice

#endif // SAILMAPS_PIPERVOICE_H
