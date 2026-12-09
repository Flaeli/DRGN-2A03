# SPDX-License-Identifier: Apache-2.0
# Copyright 2026 Flaeli (Dragon Silicon)
"""Drive the RTL with steps and tones and compare against analytic responses."""
import argparse
import cmath
import math
from pathlib import Path


RATE = 48000
AMPLITUDE = 24000
MODES = {0: ('RAW', ()), 1: ('NES', (90, 440, -14000)), 2: ('FAMICOM', (37,))}
TONES = {0: (440,), 1: (20, 90, 440, 1000, 14000, 18000), 2: (20, 37, 90, 440, 14000)}


def cases():
    for mode in MODES:
        phases = [0] * 128 + [24000] * 1200 + [-24000] * 1200 + [0] * 2400
        yield mode, 0, 0, phases
        for frequency in TONES[mode]:
            period = RATE // math.gcd(RATE, frequency)
            settle = 3200
            count = math.ceil(4800 / period) * period
            values = [round(AMPLITUDE * math.sin(math.tau * frequency * n / RATE))
                      for n in range(settle + count)]
            yield mode, frequency, settle, values


def generate(folder):
    with (folder / 'filter.in').open('w', encoding='ascii') as out:
        for mode, _, _, values in cases():
            for n, value in enumerate(values):
                print(mode if n else -1 - mode, value, file=out)


def step_error(poles, stimulus, outputs):
    state = [0.0] * len(poles)
    gains = [math.tan(math.pi * abs(hz) / RATE) for hz in poles]
    gains = [gain / (1 + gain) for gain in gains]
    error = 0
    for value, output in zip(stimulus, outputs):
        for j, (hz, gain) in enumerate(zip(poles, gains)):
            correction = (value - state[j]) * gain
            low = state[j] + correction
            state[j] = low + correction
            value = value - low if hz > 0 else low
        wanted = max(-32768, min(32767, value))
        error = max(error, abs(wanted - output))
    return error


def frequency_response(poles, frequency):
    unit_delay = cmath.exp(-1j * math.tau * frequency / RATE)
    combined = 1
    for hz in poles:
        gain = math.tan(math.pi * abs(hz) / RATE)
        pole = (1 - gain) / (1 + gain)
        low = gain / (1 + gain) * (1 + unit_delay) / (1 - pole * unit_delay)
        combined *= 1 - low if hz > 0 else low
    return combined


def check(folder):
    expected_size = sum(len(values) for _, _, _, values in cases())
    path = folder / 'filter.out'
    if path.stat().st_size > 8 * expected_size:
        raise ValueError('filter output exceeded its bound')
    samples = [int(line) for line in path.read_text().splitlines()]
    if len(samples) != expected_size:
        raise ValueError(f'expected {expected_size} filter samples, got {len(samples)}')
    position = count = 0
    for mode, frequency, start, values in cases():
        name, poles = MODES[mode]
        result = samples[position:position + len(values)]
        position += len(values)
        count += 1
        if not frequency:
            error = step_error(poles, values, result)
            tolerance = 0 if mode == 0 else 12
            if error > tolerance:
                raise ValueError(f'{name} step: error {error:.3f}, tolerance {tolerance} LSB')
            print(f'PASS {name} step: peak error {error:.3f} LSB / {tolerance} LSB')
            continue
        weight = [cmath.exp(-1j * math.tau * n * frequency / RATE) for n in range(start, len(values))]
        observed = sum(sample * w for sample, w in zip(result[start:], weight))
        source = sum(sample * w for sample, w in zip(values[start:], weight))
        wanted = frequency_response(poles, frequency)
        amplitude = 20 * math.log10(abs(observed / source))
        db_error = amplitude - 20 * math.log10(abs(wanted))
        phase_error = math.degrees(cmath.phase(observed / (source * wanted)))
        if abs(db_error) > 0.06 or abs(phase_error) > 0.5:
            raise ValueError(f'{name} {frequency} Hz: error {db_error:.3f} dB / {phase_error:.3f} degrees')
        print(f'PASS {name} {frequency:5d} Hz: {amplitude:+7.3f} dB, '
              f'error {db_error:+.3f} dB / {phase_error:+.3f} deg')
    print(f'PASS filter: {count} cases, {expected_size} samples')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('generate', 'check'))
    parser.add_argument('folder', type=Path)
    args = parser.parse_args()
    {'generate': generate, 'check': check}[args.action](args.folder)
