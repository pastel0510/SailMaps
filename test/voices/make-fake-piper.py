# Writes a tiny ONNX model with Piper's VITS signature (no metadata, like a
# real Piper voice) plus its .onnx.json, for tests that cannot download one.
import json, sys
import onnx
from onnx import helper, TensorProto
out = sys.argv[1]
inp = helper.make_tensor_value_info("input", TensorProto.INT64, [1, None])
ln = helper.make_tensor_value_info("input_lengths", TensorProto.INT64, [1])
sc = helper.make_tensor_value_info("scales", TensorProto.FLOAT, [3])
o = helper.make_tensor_value_info("output", TensorProto.FLOAT, [1, 1, None])
k = helper.make_tensor("k", TensorProto.FLOAT, [], [0.01])
ax = helper.make_tensor("ax", TensorProto.INT64, [1], [0])
nodes = [
    helper.make_node("Cast", ["input"], ["f"], to=TensorProto.FLOAT),
    helper.make_node("Mul", ["f", "k"], ["m"]),
    helper.make_node("Sin", ["m"], ["s"]),
    helper.make_node("Unsqueeze", ["s", "ax"], ["output"]),
]
g = helper.make_graph(nodes, "fakepiper", [inp, ln, sc], [o], initializer=[k, ax])
m = helper.make_model(g, opset_imports=[helper.make_opsetid("", 13)])
m.ir_version = 8
onnx.checker.check_model(m)
onnx.save(m, out + ".onnx")
ids = {"_": [0], "^": [1], "$": [2], " ": [3]}
for i, ch in enumerate("abcdefghijklmnopqrstuvwxyzæøɑɐɒɔəɛɪʊʌ.,!?'ˈˌː"):
    ids[ch] = [4 + i]
json.dump({"audio": {"sample_rate": 16000}, "espeak": {"voice": "fi"},
           "language": {"code": "fi_FI", "name_english": "Finnish"},
           "num_speakers": 1, "phoneme_id_map": ids,
           "inference": {"noise_scale": 0.667, "length_scale": 1, "noise_w": 0.8}},
          open(out + ".onnx.json", "w"), ensure_ascii=False, indent=1)
