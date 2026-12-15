#!/usr/bin/env node
/**
 * Synthesize original retro chiptune SFX + dark-dungeon looping BGM WAVs for Shadow Sweeper
 * using jsfxr (22050 Hz 16-bit mono WAVs under assets/audio/sweeper/).
 */
import fs from "node:fs";
import path from "node:path";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const jsfxrPath = "C:/Users/MDPI/.gemini/antigravity/brain/cbc5f0dd-8b49-40c0-bbdb-3341d58b13de/scratch/sfxr-tool/node_modules/jsfxr";
const { SoundEffect } = require(jsfxrPath);

const OUT_DIR = path.resolve("assets/audio/sweeper");
fs.mkdirSync(OUT_DIR, { recursive: true });

function writeWavFromSamples(filePath, samples, sampleRate = 22050) {
  const numSamples = samples.length;
  const buffer = Buffer.alloc(44 + numSamples * 2);
  buffer.write("RIFF", 0);
  buffer.writeUInt32LE(36 + numSamples * 2, 4);
  buffer.write("WAVE", 8);
  buffer.write("fmt ", 12);
  buffer.writeUInt32LE(16, 16);
  buffer.writeUInt16LE(1, 20);
  buffer.writeUInt16LE(1, 22);
  buffer.writeUInt32LE(sampleRate, 24);
  buffer.writeUInt32LE(sampleRate * 2, 28);
  buffer.writeUInt16LE(2, 32);
  buffer.writeUInt16LE(16, 34);
  buffer.write("data", 36);
  buffer.writeUInt32LE(numSamples * 2, 40);
  for (let i = 0; i < numSamples; i++) {
    const s = Math.max(-1, Math.min(1, samples[i]));
    buffer.writeInt16LE(Math.round(s * 32767), 44 + i * 2);
  }
  fs.writeFileSync(filePath, buffer);
}

function synthSfx(name, params) {
  const full = {
    oldParams: true,
    wave_type: 0,
    p_env_attack: 0,
    p_env_sustain: 0.1,
    p_env_punch: 0,
    p_env_decay: 0.18,
    p_base_freq: 0.4,
    p_freq_limit: 0,
    p_freq_ramp: 0,
    p_freq_dramp: 0,
    p_vib_strength: 0,
    p_vib_speed: 0,
    p_arp_mod: 0,
    p_arp_speed: 0,
    p_duty: 0.5,
    p_duty_ramp: 0,
    p_repeat_speed: 0,
    p_pha_offset: 0,
    p_pha_ramp: 0,
    p_lpf_freq: 1,
    p_lpf_ramp: 0,
    p_lpf_resonance: 0,
    p_hpf_freq: 0,
    p_hpf_ramp: 0,
    sound_vol: 0.35,
    sample_rate: 22050,
    sample_size: 16,
    ...params,
  };
  const effect = new SoundEffect(full);
  const raw = effect.getRawBuffer();
  const norm = raw.normalized || [];
  const sr = 22050;
  const dur = Math.max(0.01, norm.length / sr);
  const clean = new Float32Array(norm.length);
  for (let i = 0; i < norm.length; i++) {
    const t = i / sr;
    const fade = Math.min(1.0, t / 0.002) * Math.min(1.0, (dur - t) / 0.008);
    clean[i] = Math.tanh(norm[i] * 1.1) * fade;
  }
  writeWavFromSamples(path.join(OUT_DIR, `${name}.wav`), clean, sr);
}

const SFX_SPECS = {
  reveal: { wave_type: 0, p_base_freq: 0.42, p_freq_ramp: 0.18, p_env_sustain: 0.03, p_env_decay: 0.10, p_lpf_freq: 0.85, sound_vol: 0.28 },
  chord: { wave_type: 0, p_base_freq: 0.48, p_arp_mod: 0.32, p_arp_speed: 0.55, p_env_sustain: 0.07, p_env_decay: 0.16, sound_vol: 0.32 },
  flag: { wave_type: 1, p_base_freq: 0.56, p_freq_ramp: -0.18, p_env_sustain: 0.02, p_env_decay: 0.09, sound_vol: 0.28 },
  unflag: { wave_type: 1, p_base_freq: 0.38, p_freq_ramp: -0.22, p_env_sustain: 0.02, p_env_decay: 0.08, sound_vol: 0.24 },
  mine: { wave_type: 3, p_base_freq: 0.18, p_freq_ramp: -0.25, p_env_sustain: 0.12, p_env_punch: 0.65, p_env_decay: 0.42, p_lpf_freq: 0.55, sound_vol: 0.42 },
  shield_break: { wave_type: 3, p_base_freq: 0.52, p_freq_ramp: -0.35, p_env_sustain: 0.06, p_env_punch: 0.4, p_env_decay: 0.25, p_hpf_freq: 0.2, sound_vol: 0.36 },
  heart_lost: { wave_type: 1, p_base_freq: 0.28, p_freq_ramp: -0.32, p_env_sustain: 0.08, p_env_decay: 0.26, p_lpf_freq: 0.65, sound_vol: 0.36 },
  heal: { wave_type: 2, p_base_freq: 0.38, p_arp_mod: 0.42, p_arp_speed: 0.52, p_env_sustain: 0.12, p_env_decay: 0.28, sound_vol: 0.34 },
  gold: { wave_type: 0, p_base_freq: 0.62, p_arp_mod: 0.48, p_arp_speed: 0.62, p_env_sustain: 0.06, p_env_decay: 0.22, sound_vol: 0.30 },
  pickup: { wave_type: 0, p_base_freq: 0.46, p_arp_mod: 0.36, p_arp_speed: 0.48, p_env_sustain: 0.10, p_env_decay: 0.26, sound_vol: 0.34 },
  artifact: { wave_type: 1, p_base_freq: 0.34, p_freq_ramp: 0.28, p_arp_mod: 0.30, p_arp_speed: 0.45, p_env_sustain: 0.12, p_env_decay: 0.30, sound_vol: 0.36 },
  reroll: { wave_type: 0, p_base_freq: 0.32, p_repeat_speed: 0.65, p_freq_ramp: 0.14, p_env_sustain: 0.08, p_env_decay: 0.18, sound_vol: 0.28 },
  curse: { wave_type: 1, p_base_freq: 0.22, p_freq_ramp: -0.14, p_vib_strength: 0.35, p_vib_speed: 0.5, p_env_sustain: 0.16, p_env_decay: 0.36, p_lpf_freq: 0.5, sound_vol: 0.35 },
  bonfire: { wave_type: 2, p_base_freq: 0.30, p_arp_mod: 0.25, p_arp_speed: 0.42, p_env_sustain: 0.14, p_env_decay: 0.32, sound_vol: 0.32 },
  stage_win: { wave_type: 0, p_base_freq: 0.45, p_arp_mod: 0.52, p_arp_speed: 0.44, p_env_sustain: 0.16, p_env_decay: 0.34, sound_vol: 0.36 },
  boss_win: { wave_type: 0, p_base_freq: 0.40, p_arp_mod: 0.62, p_arp_speed: 0.36, p_env_sustain: 0.24, p_env_decay: 0.48, sound_vol: 0.40 },
  lose: { wave_type: 1, p_base_freq: 0.26, p_freq_ramp: -0.22, p_arp_mod: -0.30, p_arp_speed: 0.35, p_env_sustain: 0.18, p_env_decay: 0.45, sound_vol: 0.35 },
  ui_click: { wave_type: 0, p_base_freq: 0.54, p_env_sustain: 0.015, p_env_decay: 0.055, sound_vol: 0.22 },
};

for (const [name, spec] of Object.entries(SFX_SPECS)) {
  synthSfx(name, spec);
}

// Synthesize a calm, mysterious dark-dungeon 8-bit chiptune loop (12 seconds, seamless loop)
function synthBgmLoop() {
  const sr = 22050;
  const bpm = 100;
  const stepSec = 60 / bpm / 2; // eighth note = 0.3s
  const steps = 32; // 9.6 seconds exact loop
  const totalSamples = Math.floor(sr * stepSec * steps);
  const out = new Float32Array(totalSamples);

  const midiToHz = (m) => 440 * Math.pow(2, (m - 69) / 12);
  // D minor dark-fantasy progression: Dm -> Bb -> Gm -> A7
  const bass = [
    38, 0, 38, 45, 38, 0, 41, 45,
    34, 0, 34, 41, 34, 0, 38, 41,
    31, 0, 31, 38, 31, 0, 34, 38,
    33, 0, 33, 40, 33, 40, 43, 37,
  ];
  const arp = [
    62, 65, 69, 74, 69, 65, 62, 57,
    58, 62, 65, 70, 65, 62, 58, 53,
    55, 58, 62, 67, 62, 58, 55, 50,
    57, 61, 64, 69, 67, 64, 61, 57,
  ];

  for (let s = 0; s < steps; s++) {
    const start = Math.floor(s * stepSec * sr);
    const len = Math.floor(stepSec * sr);
    const bNote = bass[s];
    const aNote = arp[s];
    for (let i = 0; i < len && start + i < totalSamples; i++) {
      const t = i / sr;
      const envA = Math.exp(-t * 7.5) * Math.min(1, t / 0.008);
      const envB = Math.exp(-t * 4.2) * Math.min(1, t / 0.01);
      let sample = 0;
      if (aNote > 0) {
        const hz = midiToHz(aNote);
        const sq = Math.sin(2 * Math.PI * hz * t) >= 0 ? 1 : -1;
        sample += sq * 0.09 * envA;
      }
      if (bNote > 0) {
        const hz = midiToHz(bNote);
        const tri = (2 / Math.PI) * Math.asin(Math.sin(2 * Math.PI * hz * t));
        sample += tri * 0.16 * envB;
      }
      out[start + i] += sample;
    }
  }
  writeWavFromSamples(path.join(OUT_DIR, "bgm_sweeper.wav"), out, sr);
}

synthBgmLoop();
console.log(`Generated ${Object.keys(SFX_SPECS).length} SFX + bgm_sweeper.wav in ${OUT_DIR}`);
