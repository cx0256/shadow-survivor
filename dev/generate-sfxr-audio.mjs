#!/usr/bin/env node
/**
 * Parametric Multi-Layer Game Audio Synthesizer powered by chr15m/jsfxr.
 * Mixes multi-layer sfxr synthesis (sub-bass punch + transient/arp/filter sweep)
 * into clean 22050Hz 16-bit mono PCM WAV files for Shadow Survivors.
 */
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OUT_DIR = path.resolve(__dirname, '..', 'assets', 'audio', 'combat');
fs.mkdirSync(OUT_DIR, { recursive: true });

const require = createRequire(import.meta.url);
const sfxrModulePath = process.env.JSFXR_PATH || path.join(__dirname, 'node_modules', 'jsfxr');
const { SoundEffect, waveforms } = require(sfxrModulePath);

const SAMPLE_RATE = 22050;

function renderLayer(spec, gain = 1.0, delaySec = 0) {
  const full = {
    oldParams: true,
    wave_type: waveforms.SQUARE,
    p_env_attack: 0.0,
    p_env_sustain: 0.12,
    p_env_punch: 0.35,
    p_env_decay: 0.22,
    p_base_freq: 0.35,
    p_freq_limit: 0.0,
    p_freq_ramp: 0.0,
    p_freq_dramp: 0.0,
    p_vib_strength: 0.0,
    p_vib_speed: 0.0,
    p_arp_mod: 0.0,
    p_arp_speed: 0.0,
    p_duty: 0.5,
    p_duty_ramp: 0.0,
    p_repeat_speed: 0.0,
    p_pha_offset: 0.0,
    p_pha_ramp: 0.0,
    p_lpf_freq: 1.0,
    p_lpf_ramp: 0.0,
    p_lpf_resonance: 0.0,
    p_hpf_freq: 0.0,
    p_hpf_ramp: 0.0,
    sound_vol: 0.5,
    sample_rate: SAMPLE_RATE,
    sample_size: 16,
    ...spec,
  };
  const effect = new SoundEffect(full);
  const raw = effect.getRawBuffer();
  const norm = raw.normalized || [];
  const offset = Math.max(0, Math.round(delaySec * SAMPLE_RATE));
  return { samples: norm, gain, offset };
}

function writeMixedWav(name, layers) {
  let maxLen = 1;
  for (const l of layers) {
    maxLen = Math.max(maxLen, l.offset + l.samples.length);
  }
  const mix = new Float64Array(maxLen);
  for (const l of layers) {
    for (let i = 0; i < l.samples.length; i++) {
      mix[l.offset + i] += l.samples[i] * l.gain;
    }
  }

  // Soft-clipping & edge anti-click fade
  const pcm = Buffer.alloc(maxLen * 2);
  for (let i = 0; i < maxLen; i++) {
    const t = i / SAMPLE_RATE;
    const dur = maxLen / SAMPLE_RATE;
    const fade = Math.min(1.0, t / 0.003) * Math.min(1.0, (dur - t) / 0.012);
    const v = Math.tanh(mix[i] * 1.15) * fade;
    const s16 = Math.max(-32767, Math.min(32767, Math.round(v * 28500)));
    pcm.writeInt16LE(s16, i * 2);
  }

  const header = Buffer.alloc(44);
  header.write('RIFF', 0);
  header.writeUInt32LE(36 + pcm.length, 4);
  header.write('WAVE', 8);
  header.write('fmt ', 12);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(1, 22);
  header.writeUInt32LE(SAMPLE_RATE, 24);
  header.writeUInt32LE(SAMPLE_RATE * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write('data', 36);
  header.writeUInt32LE(pcm.length, 40);

  fs.writeFileSync(path.join(OUT_DIR, `${name}.wav`), Buffer.concat([header, pcm]));
}

// 18 upgraded combat/UI soundscapes + barrel explosion
writeMixedWav('swing', [
  renderLayer({ wave_type: waveforms.NOISE, p_env_attack: 0.02, p_env_sustain: 0.06, p_env_decay: 0.14, p_base_freq: 0.52, p_freq_ramp: -0.32, p_lpf_freq: 0.65, p_hpf_freq: 0.12 }, 0.75),
  renderLayer({ wave_type: waveforms.SAWTOOTH, p_env_attack: 0.01, p_env_sustain: 0.05, p_env_decay: 0.10, p_base_freq: 0.36, p_freq_ramp: -0.24, p_lpf_freq: 0.45 }, 0.35),
]);

writeMixedWav('hit', [
  renderLayer({ wave_type: waveforms.NOISE, p_env_sustain: 0.04, p_env_punch: 0.55, p_env_decay: 0.12, p_base_freq: 0.34, p_freq_ramp: -0.38, p_lpf_freq: 0.58 }, 0.85),
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.05, p_env_punch: 0.6, p_env_decay: 0.11, p_base_freq: 0.24, p_freq_ramp: -0.35 }, 0.75),
]);

writeMixedWav('crit', [
  renderLayer({ wave_type: waveforms.NOISE, p_env_sustain: 0.07, p_env_punch: 0.72, p_env_decay: 0.18, p_base_freq: 0.48, p_freq_ramp: -0.30, p_pha_offset: 0.12 }, 0.85),
  renderLayer({ wave_type: waveforms.SQUARE, p_env_sustain: 0.08, p_env_punch: 0.55, p_env_decay: 0.20, p_base_freq: 0.54, p_arp_mod: 0.38, p_arp_speed: 0.55 }, 0.55, 0.012),
]);

writeMixedWav('pickup', [
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.05, p_env_punch: 0.35, p_env_decay: 0.12, p_base_freq: 0.58, p_arp_mod: 0.32, p_arp_speed: 0.68 }, 0.85),
  renderLayer({ wave_type: waveforms.SQUARE, p_env_sustain: 0.03, p_env_decay: 0.09, p_base_freq: 0.70, p_duty: 0.25, p_lpf_freq: 0.7 }, 0.30, 0.015),
]);

writeMixedWav('dodge', [
  renderLayer({ wave_type: waveforms.NOISE, p_env_attack: 0.01, p_env_sustain: 0.06, p_env_decay: 0.14, p_base_freq: 0.42, p_freq_ramp: 0.22, p_lpf_freq: 0.52, p_hpf_freq: 0.18 }, 0.75),
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.05, p_env_decay: 0.11, p_base_freq: 0.28, p_freq_ramp: 0.18 }, 0.45),
]);

writeMixedWav('counter', [
  renderLayer({ wave_type: waveforms.SAWTOOTH, p_env_sustain: 0.09, p_env_punch: 0.55, p_env_decay: 0.24, p_base_freq: 0.56, p_arp_mod: 0.42, p_arp_speed: 0.62, p_lpf_freq: 0.82 }, 0.75),
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.12, p_env_decay: 0.26, p_base_freq: 0.68, p_vib_strength: 0.15, p_vib_speed: 0.45 }, 0.55, 0.025),
]);

writeMixedWav('ignite', [
  renderLayer({ wave_type: waveforms.NOISE, p_env_sustain: 0.14, p_env_punch: 0.68, p_env_decay: 0.30, p_base_freq: 0.28, p_freq_ramp: -0.14, p_pha_offset: 0.18, p_pha_ramp: -0.08 }, 0.85),
  renderLayer({ wave_type: waveforms.SAWTOOTH, p_env_sustain: 0.12, p_env_punch: 0.5, p_env_decay: 0.28, p_base_freq: 0.34, p_freq_ramp: 0.16, p_lpf_freq: 0.72 }, 0.55, 0.02),
]);

writeMixedWav('buy', [
  renderLayer({ wave_type: waveforms.SQUARE, p_env_sustain: 0.06, p_env_punch: 0.42, p_env_decay: 0.15, p_base_freq: 0.52, p_arp_mod: 0.28, p_arp_speed: 0.62, p_duty: 0.35, p_lpf_freq: 0.75 }, 0.8),
]);

writeMixedWav('fuse', [
  renderLayer({ wave_type: waveforms.SAWTOOTH, p_env_sustain: 0.09, p_env_punch: 0.48, p_env_decay: 0.24, p_base_freq: 0.46, p_arp_mod: 0.36, p_arp_speed: 0.52, p_lpf_freq: 0.78 }, 0.75),
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.11, p_env_decay: 0.26, p_base_freq: 0.62, p_arp_mod: 0.28, p_arp_speed: 0.56 }, 0.55, 0.04),
]);

writeMixedWav('evolve', [
  renderLayer({ wave_type: waveforms.SAWTOOTH, p_env_sustain: 0.16, p_env_punch: 0.52, p_env_decay: 0.34, p_base_freq: 0.45, p_arp_mod: 0.44, p_arp_speed: 0.46, p_lpf_freq: 0.82 }, 0.72),
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.18, p_env_decay: 0.36, p_base_freq: 0.60, p_vib_strength: 0.18, p_vib_speed: 0.38 }, 0.58, 0.05),
]);

writeMixedWav('levelup', [
  renderLayer({ wave_type: waveforms.SQUARE, p_env_sustain: 0.12, p_env_punch: 0.45, p_env_decay: 0.28, p_base_freq: 0.50, p_arp_mod: 0.40, p_arp_speed: 0.48, p_duty: 0.3, p_lpf_freq: 0.80 }, 0.68),
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.15, p_env_decay: 0.30, p_base_freq: 0.64, p_arp_mod: 0.32, p_arp_speed: 0.50 }, 0.60, 0.045),
]);

writeMixedWav('lightning', [
  renderLayer({ wave_type: waveforms.NOISE, p_env_sustain: 0.05, p_env_punch: 0.65, p_env_decay: 0.16, p_base_freq: 0.66, p_freq_ramp: -0.28, p_pha_offset: 0.24, p_hpf_freq: 0.15 }, 0.82),
  renderLayer({ wave_type: waveforms.SQUARE, p_env_sustain: 0.04, p_env_decay: 0.13, p_base_freq: 0.72, p_freq_ramp: -0.38, p_duty: 0.18 }, 0.45),
]);

writeMixedWav('execute', [
  renderLayer({ wave_type: waveforms.NOISE, p_env_sustain: 0.06, p_env_punch: 0.75, p_env_decay: 0.18, p_base_freq: 0.38, p_freq_ramp: -0.34 }, 0.80),
  renderLayer({ wave_type: waveforms.SAWTOOTH, p_env_sustain: 0.08, p_env_punch: 0.55, p_env_decay: 0.20, p_base_freq: 0.62, p_freq_ramp: -0.22, p_lpf_freq: 0.78 }, 0.62, 0.018),
]);

writeMixedWav('barrel', [
  renderLayer({ wave_type: waveforms.NOISE, p_env_sustain: 0.16, p_env_punch: 0.82, p_env_decay: 0.36, p_base_freq: 0.22, p_freq_ramp: -0.18, p_lpf_freq: 0.62 }, 0.92),
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.12, p_env_punch: 0.70, p_env_decay: 0.28, p_base_freq: 0.18, p_freq_ramp: -0.26 }, 0.75),
]);

writeMixedWav('boss_warn', [
  renderLayer({ wave_type: waveforms.SAWTOOTH, p_env_attack: 0.04, p_env_sustain: 0.18, p_env_punch: 0.40, p_env_decay: 0.28, p_base_freq: 0.22, p_vib_strength: 0.25, p_vib_speed: 0.42, p_lpf_freq: 0.52 }, 0.85),
]);

writeMixedWav('hurt', [
  renderLayer({ wave_type: waveforms.NOISE, p_env_sustain: 0.06, p_env_punch: 0.62, p_env_decay: 0.16, p_base_freq: 0.30, p_freq_ramp: -0.32, p_lpf_freq: 0.55 }, 0.82),
  renderLayer({ wave_type: waveforms.SAWTOOTH, p_env_sustain: 0.06, p_env_decay: 0.15, p_base_freq: 0.26, p_freq_ramp: -0.28, p_lpf_freq: 0.45 }, 0.58),
]);

writeMixedWav('win', [
  renderLayer({ wave_type: waveforms.SQUARE, p_env_sustain: 0.18, p_env_punch: 0.42, p_env_decay: 0.38, p_base_freq: 0.46, p_arp_mod: 0.34, p_arp_speed: 0.42, p_duty: 0.38, p_lpf_freq: 0.78 }, 0.68),
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.22, p_env_decay: 0.42, p_base_freq: 0.58, p_arp_mod: 0.38, p_arp_speed: 0.44 }, 0.62, 0.07),
]);

writeMixedWav('lose', [
  renderLayer({ wave_type: waveforms.SAWTOOTH, p_env_sustain: 0.18, p_env_decay: 0.40, p_base_freq: 0.34, p_freq_ramp: -0.16, p_arp_mod: -0.24, p_arp_speed: 0.38, p_lpf_freq: 0.52 }, 0.78),
]);

writeMixedWav('spring', [
  renderLayer({ wave_type: waveforms.SINE, p_env_sustain: 0.10, p_env_punch: 0.38, p_env_decay: 0.28, p_base_freq: 0.52, p_freq_ramp: 0.22, p_arp_mod: 0.36, p_arp_speed: 0.48 }, 0.68),
  renderLayer({ wave_type: waveforms.SQUARE, p_env_sustain: 0.08, p_env_decay: 0.24, p_base_freq: 0.64, p_arp_mod: 0.42, p_arp_speed: 0.52, p_duty: 0.28, p_lpf_freq: 0.72 }, 0.38, 0.04),
]);

// Seamless dark-ambient dungeon loop (4.0s exact cycle)
{
  const dur = 4.0;
  const len = Math.floor(dur * SAMPLE_RATE);
  const pcm = Buffer.alloc(len * 2);
  for (let i = 0; i < len; i++) {
    const t = i / SAMPLE_RATE;
    const pad = Math.sin(2 * Math.PI * 55 * t) * 0.20
      + Math.sin(2 * Math.PI * 82.5 * t) * (0.11 + 0.06 * Math.sin(2 * Math.PI * 0.5 * t))
      + Math.sin(2 * Math.PI * 110 * t) * (0.07 + 0.04 * Math.cos(2 * Math.PI * 0.25 * t))
      + Math.sin(2 * Math.PI * 165 * t) * (0.045 * Math.max(0, Math.sin(2 * Math.PI * 1.0 * t)));
    const pulse = Math.sin(2 * Math.PI * 110 * ((t * 2) % 1)) * Math.exp(-((t * 2) % 1) * 11) * 0.10;
    const s16 = Math.max(-32767, Math.min(32767, Math.round((pad + pulse) * 26000)));
    pcm.writeInt16LE(s16, i * 2);
  }
  const header = Buffer.alloc(44);
  header.write('RIFF', 0);
  header.writeUInt32LE(36 + pcm.length, 4);
  header.write('WAVE', 8);
  header.write('fmt ', 12);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(1, 22);
  header.writeUInt32LE(SAMPLE_RATE, 24);
  header.writeUInt32LE(SAMPLE_RATE * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write('data', 36);
  header.writeUInt32LE(pcm.length, 40);
  fs.writeFileSync(path.join(OUT_DIR, 'bgm_loop.wav'), Buffer.concat([header, pcm]));
}

console.log('Synthesized 19 multi-layer jsfxr WAV sound effects into', OUT_DIR);
