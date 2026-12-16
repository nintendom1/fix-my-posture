// Mood music with a crossfade, and sound cues. Browsers only allow sound after a click or key press, so a refused
// start is simply tried again at the next one.

export class Sound {
  constructor(crossfadeSeconds, muted) {
    this.crossfadeSeconds = crossfadeSeconds;
    this.muted = muted;
    this.current = null;
    const retry = () => {
      if (this.current?.audio.paused) this.current.audio.play().catch(() => {});
    };
    addEventListener("pointerdown", retry);
    addEventListener("keydown", retry);
  }

  setMuted(muted) {
    this.muted = muted;
    if (this.current) this.current.audio.muted = muted;
  }

  music(url, gainDb = 0) {
    if ((this.current?.url ?? null) === (url ?? null)) return;
    const leaving = this.current;
    if (leaving) this.fade(leaving, 0, () => leaving.audio.pause());
    this.current = null;
    if (!url) return;
    const audio = new Audio(url);
    audio.loop = true;
    audio.volume = 0;
    audio.muted = this.muted;
    this.current = { url, audio };
    audio.play().catch(() => {});
    this.fade(this.current, Math.min(1, 10 ** (gainDb / 20)));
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
