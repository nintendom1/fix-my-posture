// Mood music with a crossfade, and sound cues. Browsers only allow sound after a click or key press, so a refused
// start is simply tried again at the next one.

export class Sound {
  constructor(crossfadeSeconds, muted) {
    this.crossfadeSeconds = crossfadeSeconds;
    this.muted = muted;
    this.current = null;
    /** Mood tracks still sounding, the one fading out included. */
    this.playing = new Set();
    /** The track being tried out in the Music panel, and who to tell when it stops. */
    this.trial = null;
    const retry = () => {
      if (this.current?.audio.paused) this.current.audio.play().catch(() => {});
    };
    addEventListener("pointerdown", retry);
    addEventListener("keydown", retry);
  }

  setMuted(muted) {
    this.muted = muted;
    for (const track of this.playing) track.audio.muted = muted;
    if (this.trial) this.trial.audio.muted = muted;
  }

  music(url, gainDb = 0) {
    if ((this.current?.url ?? null) === (url ?? null)) return;
    if (url) this.stopAudition();
    const leaving = this.current;
    if (leaving) this.fade(leaving, 0, () => this.silence(leaving));
    this.current = null;
    if (!url) return;
    const audio = new Audio(url);
    audio.loop = true;
    audio.volume = 0;
    audio.muted = this.muted;
    this.current = { url, audio };
    this.playing.add(this.current);
    audio.play().catch(() => {});
    this.fade(this.current, Math.min(1, 10 ** (gainDb / 20)));
  }

  silence(track) {
    clearInterval(track.timer);
    track.audio.pause();
    this.playing.delete(track);
  }

  /** Plays one track alone, at the volume the app gives it. */
  audition(url, gainDb, loops, stopped) {
    this.stopAudition();
    for (const track of this.playing) this.silence(track);
    this.current = null;
    const audio = new Audio(url);
    audio.loop = loops;
    audio.volume = Math.min(1, 10 ** (gainDb / 20));
    audio.muted = this.muted;
    audio.onended = () => this.stopAudition();
    this.trial = { audio, stopped };
    audio.play().catch(() => this.stopAudition());
  }

  stopAudition() {
    const trial = this.trial;
    if (!trial) return;
    this.trial = null;
    trial.audio.onended = null;
    trial.audio.pause();
    trial.stopped();
  }

  fade(track, target, done) {
    clearInterval(track.timer);
    const from = track.audio.volume;
    const start = performance.now();
    track.timer = setInterval(() => {
      const share = Math.min(1, (performance.now() - start) / (this.crossfadeSeconds * 1000 || 1));
      track.audio.volume = from + (target - from) * share;
      if (share === 1) {
        clearInterval(track.timer);
        done?.();
      }
    }, 30);
  }

  cue(url) {
    if (!url || this.muted) return;
    new Audio(url).play().catch(() => {});
  }
}
