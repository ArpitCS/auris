"use client";

import { Pause, Play } from "lucide-react";
import { useMemo, useRef, useState } from "react";
import { cn } from "@/lib/cn";

type Sample = { id: string; name: string; detail: string; src: string };

const BARS = 64;

function formatTime(seconds: number) {
  if (!Number.isFinite(seconds)) return "0:00";
  const s = Math.floor(seconds);
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
}

export function SamplePlayer({ samples, text }: { samples: readonly Sample[]; text: string }) {
  const audioRef = useRef<HTMLAudioElement>(null);
  const [activeId, setActiveId] = useState(samples[0].id);
  const [playing, setPlaying] = useState(false);
  const [time, setTime] = useState(0);
  const [duration, setDuration] = useState(0);

  const active = samples.find((s) => s.id === activeId) ?? samples[0];
  const progress = duration > 0 ? time / duration : 0;

  // A fixed, pleasant-looking silhouette; the real audio is what you hear.
  const heights = useMemo(
    () =>
      Array.from({ length: BARS }, (_, i) =>
        Math.round(22 + 78 * Math.abs(Math.sin(i * 0.52) * Math.cos(i * 0.21 + 1.1) + 0.25 * Math.sin(i * 1.7))),
      ),
    [],
  );

  function play(id: string) {
    const audio = audioRef.current;
    if (!audio) return;
    if (id === activeId) {
      if (audio.paused) void audio.play().catch(() => setPlaying(false));
      else audio.pause();
      return;
    }
    const next = samples.find((s) => s.id === id);
    if (!next) return;
    setActiveId(id);
    setTime(0);
    setDuration(0);
    audio.src = next.src;
    void audio.play().catch(() => setPlaying(false));
  }

  function seek(fraction: number) {
    const audio = audioRef.current;
    if (!audio || !duration) return;
    audio.currentTime = Math.min(Math.max(fraction, 0), 1) * duration;
  }

  const head = Math.floor(progress * BARS);

  return (
    <div className="grid gap-6 lg:grid-cols-[260px_1fr]">
      <div role="radiogroup" aria-label="Choose a voice" className="grid grid-cols-2 gap-3 lg:grid-cols-1">
        {samples.map((s) => {
          const selected = s.id === activeId;
          return (
            <button
              key={s.id}
              type="button"
              role="radio"
              aria-checked={selected}
              onClick={() => play(s.id)}
              className={cn(
                "group flex items-center gap-3 rounded-2xl border p-3.5 text-left transition-all duration-200",
                selected
                  ? "border-accent/50 bg-surface shadow-[0_10px_30px_-18px_var(--glow)]"
                  : "border-line bg-surface/40 hover:-translate-y-0.5 hover:bg-surface",
              )}
            >
              <span
                className={cn(
                  "grid size-9 shrink-0 place-items-center rounded-full transition-colors",
                  selected ? "bg-accent-solid text-white" : "bg-line text-muted group-hover:text-text",
                )}
              >
                {selected && playing ? (
                  <Pause className="size-4" aria-hidden />
                ) : (
                  <Play className="size-4 translate-x-px" aria-hidden />
                )}
              </span>
              <span>
                <span className="block text-[15px] font-semibold">{s.name}</span>
                <span className="block text-xs text-muted">{s.detail}</span>
              </span>
            </button>
          );
        })}
      </div>

      <div className="rounded-3xl border border-line bg-surface p-6 shadow-[var(--shadow)] sm:p-8">
        <div className="flex items-baseline justify-between">
          <p className="text-sm text-muted">
            <span className="font-semibold text-text">{active.name}</span> · {active.detail}
          </p>
          <p className="font-mono text-xs tabular-nums text-muted">
            {formatTime(time)} / {formatTime(duration)}
          </p>
        </div>

        <div
          role="slider"
          tabIndex={0}
          aria-label="Playback position"
          aria-valuemin={0}
          aria-valuemax={100}
          aria-valuenow={Math.round(progress * 100)}
          onClick={(e) => {
            const rect = e.currentTarget.getBoundingClientRect();
            seek((e.clientX - rect.left) / rect.width);
          }}
          onKeyDown={(e) => {
            if (e.key === "ArrowRight") seek(progress + 0.05);
            if (e.key === "ArrowLeft") seek(progress - 0.05);
          }}
          className="mt-6 flex h-24 cursor-pointer items-center gap-[3px]"
        >
          {heights.map((h, i) => {
            const played = i < head;
            const near = playing && Math.abs(i - head) < 5;
            return (
              <span
                key={i}
                style={{ height: `${h}%`, ["--i" as string]: i }}
                className={cn(
                  "w-full flex-1 origin-center rounded-full transition-colors duration-200",
                  played ? "bg-accent" : "bg-line-strong",
                  near && "bar-live",
                )}
              />
            );
          })}
        </div>

        <blockquote className="mt-6 border-l-2 border-accent/40 pl-4 font-serif text-lg italic leading-relaxed text-text/90">
          {text}
        </blockquote>
        <p className="mt-3 text-xs text-muted">
          Generated by Auris on a Mac. <em>Pride and Prejudice</em>, Jane Austen (public domain).
        </p>
      </div>

      <audio
        ref={audioRef}
        src={active.src}
        preload="none"
        onPlay={() => setPlaying(true)}
        onPause={() => setPlaying(false)}
        onEnded={() => {
          setPlaying(false);
          setTime(0);
        }}
        onTimeUpdate={(e) => setTime(e.currentTarget.currentTime)}
        onLoadedMetadata={(e) => setDuration(e.currentTarget.duration)}
        onDurationChange={(e) => setDuration(e.currentTarget.duration)}
      />
    </div>
  );
}
