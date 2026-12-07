# Generate the 4 notification sounds used by the example app.
# Run: python3 tools/generate_sounds.py
#
# The wav files are iOS bundle resources in example/ios/Runner. Android reads
# mp3 files from example/android/app/src/main/res/raw. Convert them with:
#   ffmpeg -y -i example/ios/Runner/chime.wav -codec:a libmp3lame -q:a 4 example/android/app/src/main/res/raw/chime.mp3
#   ffmpeg -y -i example/ios/Runner/success.wav -codec:a libmp3lame -q:a 4 example/android/app/src/main/res/raw/success.mp3
#   ffmpeg -y -i example/ios/Runner/alert.wav -codec:a libmp3lame -q:a 4 example/android/app/src/main/res/raw/alert.mp3
#   ffmpeg -y -i example/ios/Runner/error.wav -codec:a libmp3lame -q:a 4 example/android/app/src/main/res/raw/error.mp3
#
# Sounds are short sine chimes (about 1 second), calm and professional.
#   chime  : default, E5 then B5, for status changes and new responses
#   success: ascending C5-E5-G5, for confirmations, activation, availability
#   alert  : two-tone A4 then E5, for price change, quantity change, replies
#   error  : soft descending G4-E4, for rejections
import wave
import math
import struct
from pathlib import Path

SR = 44100
OUT_DIR = Path(__file__).resolve().parent.parent / 'example' / 'ios' / 'Runner'


def render(name, notes, dur, amp=0.5):
    frames = []
    for i in range(int(SR * dur)):
        t = i / SR
        s = 0.0
        for freq, start, length in notes:
            if t >= start:
                lt = t - start
                if lt <= length:
                    env = math.exp(-4.0 * lt / length)
                    s += amp * math.sin(2 * math.pi * freq * lt) * env
                    s += 0.15 * math.sin(2 * math.pi * freq * 2 * lt) * env
        frames.append(struct.pack('<h', int(max(-1.0, min(1.0, s)) * 32767)))
    out = OUT_DIR / f'{name}.wav'
    out.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(out), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b''.join(frames))
    print('wrote', out)


render('chime', [(659.25, 0.0, 0.55), (987.77, 0.35, 0.85)], 1.2)
render('success', [(523.25, 0.0, 0.5), (659.25, 0.18, 0.5), (783.99, 0.36, 0.7)], 1.2)
render('alert', [(440.0, 0.0, 0.35), (659.25, 0.35, 0.5)], 1.0)
render('error', [(392.0, 0.0, 0.5), (329.63, 0.3, 0.7)], 1.1, amp=0.4)
