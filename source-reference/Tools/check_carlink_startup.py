"""先复现 0.2.15 的占位尺寸错误，再验证实际媒体工作线程启动、切源及退出重连。"""
from pathlib import Path
import subprocess
import sys

upstream = Path(sys.argv[1]).resolve()
path = upstream / "rust/oxp-clink/src/placeholder.rs"
original = path.read_text(encoding="utf-8")
fixed = '"/../../kotlin/clink/src/main/resources/qiyuan-placeholder-1280x640.h264"'
old = '"/../../kotlin/clink/src/main/resources/placeholder-1280x720.h264"'
assert original.count(fixed) == 1 and old not in original
command = ["cargo", "test", "--locked", "--manifest-path", str(upstream / "rust/oxp-clink/Cargo.toml"), "--test", "transport"]
try:
    path.write_text(original.replace(fixed, old), encoding="utf-8")
    # 只恢复旧占位素材来复现，不能靠删除校验或改变断言得到通过结果。
    result = subprocess.run(command + ["qiyuan_startup_emits_placeholder_without_any_live_source", "--", "--nocapture"],
                            text=True, capture_output=True)
    output = result.stdout + result.stderr
    assert result.returncode != 0 and "placeholder_timing_mismatch" in output, output[-6000:]
    print("Confirmed regression: old 1280x720 placeholder fails 1280x640 startup with placeholder_timing_mismatch", flush=True)
finally:
    path.write_text(original, encoding="utf-8")

subprocess.run(command + ["qiyuan_startup_", "--", "--nocapture"], check=True)
print("Fixed startup passed: no-source placeholder, RTP output, live transition and reconnect", flush=True)
