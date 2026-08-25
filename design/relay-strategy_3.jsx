import React, { useState, useMemo } from 'react';

export default function RelayStrategy() {
  const [hisPace, setHisPace] = useState(325);
  const [herPace, setHerPace] = useState(648);
  const [hisStint, setHisStint] = useState(6);
  const [herStint, setHerStint] = useState(1);
  const [duration, setDuration] = useState(10000);
  const trackM = 400;
  const baseline = 63;

  const calc = (hp, wp, hs, ws, dur) => {
    const hisLap = (hp * trackM) / 1000;
    const herLap = (wp * trackM) / 1000;
    const cycleT = hs * hisLap + ws * herLap;
    const cycleLaps = hs + ws;
    const cycles = dur / cycleT;
    return {
      hisLap, herLap, cycleT, cycles,
      totalLaps: cycles * cycleLaps,
      totalDist: cycles * cycleLaps * trackM,
      hisLaps: cycles * hs,
      herLaps: cycles * ws,
      hisTime: cycles * hs * hisLap,
      herTime: cycles * ws * herLap,
    };
  };

  const r = useMemo(
    () => calc(hisPace, herPace, hisStint, herStint, duration),
    [hisPace, herPace, hisStint, herStint, duration]
  );

  const fmtPace = (s) => {
    const m = Math.floor(s / 60), sec = Math.round(s % 60);
    return `${m}:${String(sec).padStart(2, '0')}`;
  };

  const fmtHMS = (s) => {
    const h = Math.floor(s / 3600);
    const m = Math.floor((s % 3600) / 60);
    const sec = Math.round(s % 60);
    if (h > 0) return `${h}h ${String(m).padStart(2, '0')}m`;
    if (m > 0) return `${m}m ${String(sec).padStart(2, '0')}s`;
    return `${sec}s`;
  };

  const totalLapsInt = Math.floor(r.totalLaps);
  const diff = totalLapsInt - baseline;
  const avgSecPerKm = duration / ((totalLapsInt * trackM) / 1000);

  const sensitivity = [];
  for (let i = 1; i <= 10; i++) {
    const s = calc(hisPace, herPace, i, herStint, duration);
    sensitivity.push({ stint: i, laps: Math.floor(s.totalLaps) });
  }
  const maxSens = Math.max(...sensitivity.map(s => s.laps));
  const minSens = Math.min(...sensitivity.map(s => s.laps));

  const totalBlocks = hisStint + herStint;
  const showBlocks = totalBlocks <= 14;
  const blocks = showBlocks
    ? [...Array(hisStint).fill('you'), ...Array(herStint).fill('her')]
    : null;

  return (
    <>
      <style>{`
        @import url('https://fonts.googleapis.com/css2?family=Fraunces:ital,opsz,wght@0,9..144,500;0,9..144,700;0,9..144,900;1,9..144,500&family=Nunito:wght@400;500;600;700;800&family=JetBrains+Mono:wght@500;600&display=swap');

        :root {
          --sand: #fdf5e8;
          --sand-deep: #f7ead0;
          --cream: #fefcf7;
          --paper: #ffffff;
          --ink: #1a3a47;
          --ink-soft: #4a6470;
          --driftwood: #8a7a68;
          --driftwood-soft: #c4b6a4;
          --ocean: #3aa6c2;
          --ocean-mid: #7ccad8;
          --ocean-deep: #1d7e96;
          --ocean-soft: #d4eef5;
          --hibiscus: #e85a7a;
          --hibiscus-mid: #f5a5b8;
          --hibiscus-deep: #c43960;
          --hibiscus-soft: #fbdde4;
          --palm: #6fa84e;
          --palm-soft: #d6e9c8;
          --sun: #f5b342;
          --sun-soft: #fde9c4;
          --clay: #d4624a;
        }

        .f-display { font-family: 'Fraunces', Georgia, serif; }
        .f-body { font-family: 'Nunito', system-ui, sans-serif; }
        .f-mono { font-family: 'JetBrains Mono', ui-monospace, monospace; font-feature-settings: 'tnum'; }

        .wave-bg {
          background:
            radial-gradient(ellipse 600px 200px at 30% -50px, rgba(58, 166, 194, 0.18), transparent 70%),
            radial-gradient(ellipse 500px 200px at 80% 100%, rgba(232, 90, 122, 0.12), transparent 70%),
            var(--sand);
        }

        .soft-card {
          background: var(--paper);
          border-radius: 24px;
          box-shadow:
            0 1px 0 rgba(26, 58, 71, 0.04),
            0 4px 16px -4px rgba(26, 58, 71, 0.08);
        }

        .leaf-divider {
          height: 1px;
          background: linear-gradient(90deg, transparent, var(--driftwood-soft) 30%, var(--driftwood-soft) 70%, transparent);
        }

        input[type=range] {
          -webkit-appearance: none;
          appearance: none;
          background: transparent;
          width: 100%;
          height: 32px;
        }
        input[type=range]::-webkit-slider-runnable-track {
          height: 8px;
          background: var(--sand-deep);
          border-radius: 999px;
        }
        input[type=range]::-webkit-slider-thumb {
          -webkit-appearance: none;
          appearance: none;
          height: 28px;
          width: 28px;
          background: var(--paper);
          border: 3px solid var(--ocean);
          border-radius: 50%;
          margin-top: -10px;
          cursor: pointer;
          box-shadow: 0 2px 8px rgba(26, 58, 71, 0.15);
        }
        input[type=range]::-moz-range-track {
          height: 8px;
          background: var(--sand-deep);
          border-radius: 999px;
        }
        input[type=range]::-moz-range-thumb {
          height: 28px;
          width: 28px;
          background: var(--paper);
          border: 3px solid var(--ocean);
          border-radius: 50%;
          cursor: pointer;
          box-shadow: 0 2px 8px rgba(26, 58, 71, 0.15);
        }
        input[type=range].hib::-webkit-slider-thumb { border-color: var(--hibiscus); }
        input[type=range].hib::-moz-range-thumb { border-color: var(--hibiscus); }

        @keyframes sway {
          0%, 100% { transform: rotate(-3deg); }
          50% { transform: rotate(3deg); }
        }
        .sway { animation: sway 4s ease-in-out infinite; transform-origin: center; }

        .pill-stripe-you {
          background:
            repeating-linear-gradient(135deg,
              var(--ocean) 0 14px,
              var(--ocean-deep) 14px 28px);
        }
        .pill-stripe-her {
          background:
            repeating-linear-gradient(135deg,
              var(--hibiscus) 0 14px,
              var(--hibiscus-deep) 14px 28px);
        }
      `}</style>

      <div className="f-body min-h-screen wave-bg text-[var(--ink)] pb-16">
        {/* Header */}
        <div className="relative px-5 pt-8 pb-6">
          <div className="absolute top-6 right-4 sway opacity-80">
            <Hibiscus size={56} />
          </div>
          <div className="text-xs tracking-wider text-[var(--ocean-deep)] font-bold uppercase">
            Kraft 10tausend · 2026
          </div>
          <h1 className="f-display font-black text-[44px] leading-[1.05] mt-2 text-[var(--ink)]">
            Relay
            <br />
            <span className="italic font-medium text-[var(--hibiscus)]">strategy</span>
          </h1>
          <p className="mt-3 text-sm text-[var(--ink-soft)] leading-relaxed max-w-[18rem]">
            How far can you and your wife go together in 10,000 seconds?
          </p>
          <div className="mt-3 inline-flex items-center gap-2 text-xs text-[var(--driftwood)] bg-[var(--sun-soft)] px-3 py-1.5 rounded-full">
            <span className="w-1.5 h-1.5 rounded-full bg-[var(--sun)]" />
            <span className="f-mono">Solo 2025 · 63 laps · 25.2 km</span>
          </div>
        </div>

        {/* Hero result */}
        <div className="px-5">
          <div className="soft-card p-6 relative overflow-hidden">
            <div className="absolute -top-6 -right-6 opacity-[0.08]">
              <Hibiscus size={140} />
            </div>
            <div className="text-xs text-[var(--ink-soft)] font-semibold uppercase tracking-wider">
              Together you'd cover
            </div>
            <div className="flex items-baseline gap-3 mt-2">
              <span className="f-display font-black text-[88px] text-[var(--ink)] leading-none">
                {totalLapsInt}
              </span>
              <div className="flex flex-col gap-0.5 pb-2">
                <span className="text-sm text-[var(--ink-soft)] font-bold">laps</span>
                <span className="f-mono text-sm text-[var(--driftwood)]">
                  {(r.totalDist / 1000).toFixed(2)} km
                </span>
              </div>
            </div>
            <div className="mt-4 flex flex-wrap gap-2">
              <div
                className={`text-xs px-3 py-1.5 rounded-full font-bold ${
                  diff > 0
                    ? 'bg-[var(--palm-soft)] text-[var(--palm)]'
                    : diff < 0
                    ? 'bg-[#fde0d8] text-[var(--clay)]'
                    : 'bg-[var(--sand-deep)] text-[var(--driftwood)]'
                }`}
              >
                {diff > 0 ? '↑ ' : diff < 0 ? '↓ ' : ''}
                {diff > 0 ? `${diff} more than solo` : diff < 0 ? `${Math.abs(diff)} fewer than solo` : 'matches solo'}
              </div>
              <div className="text-xs px-3 py-1.5 rounded-full bg-[var(--ocean-soft)] text-[var(--ocean-deep)] font-bold">
                avg {fmtPace(avgSecPerKm)}/km
              </div>
              <div className="text-xs px-3 py-1.5 rounded-full bg-[var(--sand-deep)] text-[var(--driftwood)] font-bold">
                {r.cycles.toFixed(1)} cycles
              </div>
            </div>
          </div>
        </div>

        {/* Cycle pattern */}
        <div className="px-5 mt-6">
          <div className="flex justify-between items-baseline mb-3">
            <h2 className="f-display text-lg font-bold text-[var(--ink)]">
              One cycle
            </h2>
            <div className="text-xs text-[var(--driftwood)] f-mono">
              {fmtHMS(r.cycleT)} · {(hisStint + herStint) * trackM} m
            </div>
          </div>
          {showBlocks ? (
            <div className="flex gap-1.5 h-16">
              {blocks.map((b, i) => (
                <div
                  key={i}
                  className={`flex-1 flex flex-col items-center justify-center min-w-0 rounded-2xl text-[var(--ink)] ${
                    b === 'you' ? 'bg-[var(--ocean-mid)]' : 'bg-[var(--hibiscus-mid)]'
                  }`}
                >
                  <div className="text-sm font-bold leading-none">
                    {b === 'you' ? 'You' : 'Wife'}
                  </div>
                  <div className="f-mono text-[10px] opacity-80 mt-1">
                    {b === 'you' ? fmtPace(r.hisLap) : fmtPace(r.herLap)}
                  </div>
                </div>
              ))}
            </div>
          ) : (
            <div className="soft-card p-4 flex items-center gap-3">
              <div className="bg-[var(--ocean-mid)] text-[var(--ink)] px-4 py-3 rounded-2xl">
                <div className="font-bold leading-none">{hisStint} × You</div>
                <div className="f-mono text-[10px] mt-1 opacity-80">{fmtPace(r.hisLap)} each</div>
              </div>
              <div className="text-[var(--driftwood)] font-bold">+</div>
              <div className="bg-[var(--hibiscus-mid)] text-[var(--ink)] px-4 py-3 rounded-2xl">
                <div className="font-bold leading-none">{herStint} × Wife</div>
                <div className="f-mono text-[10px] mt-1 opacity-80">{fmtPace(r.herLap)} each</div>
              </div>
            </div>
          )}
          <div className="flex gap-4 mt-3 text-xs">
            <span className="flex items-center gap-2 text-[var(--ocean-deep)] font-semibold">
              <span className="w-3 h-3 rounded-full bg-[var(--ocean)]" />
              You — running
            </span>
            <span className="flex items-center gap-2 text-[var(--hibiscus-deep)] font-semibold">
              <span className="w-3 h-3 rounded-full bg-[var(--hibiscus)]" />
              Wife — walking
            </span>
          </div>
        </div>

        <div className="leaf-divider mx-5 mt-8" />

        {/* Breakdown */}
        <div className="px-5 mt-6">
          <h2 className="f-display text-lg font-bold text-[var(--ink)] mb-3">
            The breakdown
          </h2>
          <div className="grid grid-cols-2 gap-3">
            <Stat label="Your laps" value={Math.floor(r.hisLaps)} tone="ocean" />
            <Stat label="Her laps" value={Math.floor(r.herLaps)} tone="hibiscus" />
            <Stat label="Your distance" value={`${(r.hisLaps * trackM / 1000).toFixed(1)} km`} tone="ocean" />
            <Stat label="Her distance" value={`${(r.herLaps * trackM / 1000).toFixed(1)} km`} tone="hibiscus" />
            <Stat label="Time running" value={fmtHMS(r.hisTime)} tone="ocean" />
            <Stat label="Time walking" value={fmtHMS(r.herTime)} tone="hibiscus" />
          </div>
        </div>

        {/* Controls */}
        <div className="px-5 mt-8 space-y-6">
          <Section title="How you'll trade off">
            <Stepper
              label="Your laps per turn"
              value={hisStint}
              onChange={setHisStint}
              min={1}
              max={15}
              tone="ocean"
            />
            <Stepper
              label="Her laps per turn"
              value={herStint}
              onChange={setHerStint}
              min={1}
              max={6}
              tone="hibiscus"
            />
          </Section>

          <Section title="Your running pace">
            <Slider
              value={hisPace}
              onChange={setHisPace}
              min={260}
              max={420}
              display={`${fmtPace(hisPace)}/km`}
              sub={`${fmtPace(r.hisLap)} per 400 m lap`}
              tone="ocean"
            />
          </Section>

          <Section title="Wife's walking pace">
            <Slider
              value={herPace}
              onChange={setHerPace}
              min={420}
              max={900}
              display={`${fmtPace(herPace)}/km`}
              sub={`${fmtPace(r.herLap)} per 400 m lap`}
              tone="hibiscus"
            />
          </Section>

          <Section title="How long you're racing">
            <Slider
              value={duration}
              onChange={setDuration}
              min={1800}
              max={14400}
              step={300}
              display={fmtHMS(duration)}
              sub={`${duration.toLocaleString()} seconds`}
              tone="ocean"
            />
          </Section>
        </div>

        {/* Sensitivity */}
        <div className="px-5 mt-8">
          <h2 className="f-display text-lg font-bold text-[var(--ink)] mb-1">
            Stint length matters
          </h2>
          <p className="text-sm text-[var(--ink-soft)] mb-4">
            How total laps change as you adjust your turn length.
          </p>
          <div className="soft-card p-4">
            <div className="flex items-end gap-2 h-36">
              {sensitivity.map(s => {
                const range = maxSens - minSens || 1;
                const h = 18 + ((s.laps - minSens) / range) * 82;
                const active = s.stint === hisStint;
                return (
                  <div key={s.stint} className="flex-1 flex flex-col items-center gap-1.5">
                    <div
                      className={`text-xs f-mono font-bold ${
                        active ? 'text-[var(--ocean-deep)]' : 'text-[var(--driftwood)]'
                      }`}
                    >
                      {s.laps}
                    </div>
                    <div className="w-full flex items-end" style={{ height: '92px' }}>
                      <div
                        className={`w-full rounded-t-lg transition-all ${
                          active ? 'bg-[var(--ocean)]' : 'bg-[var(--ocean-soft)]'
                        }`}
                        style={{ height: `${h}%` }}
                      />
                    </div>
                    <div
                      className={`text-xs font-bold ${
                        active ? 'text-[var(--ocean-deep)]' : 'text-[var(--driftwood)]'
                      }`}
                    >
                      {s.stint}
                    </div>
                  </div>
                );
              })}
            </div>
            <div className="text-xs text-[var(--driftwood)] text-center mt-3 font-semibold">
              Your laps per turn
            </div>
          </div>
        </div>

        {/* Buttons */}
        <div className="px-5 mt-6 flex gap-3">
          <button
            onClick={() => {
              setHisPace(325); setHerPace(648);
              setHisStint(6); setHerStint(1);
              setDuration(10000);
            }}
            className="flex-1 py-3.5 rounded-2xl bg-[var(--paper)] border-2 border-[var(--sand-deep)] active:bg-[var(--sand)] text-sm font-bold text-[var(--ink)]"
          >
            Reset
          </button>
          <button
            onClick={() => {
              setHisPace(395);
              setHisStint(1000);
              setHerStint(0);
            }}
            className="flex-1 py-3.5 rounded-2xl bg-[var(--ocean-mid)] active:bg-[var(--ocean-soft)] text-sm font-bold text-[var(--ink)]"
          >
            Solo mode
          </button>
        </div>

        {/* Footer */}
        <div className="px-5 mt-10">
          <div className="leaf-divider mb-5" />
          <div className="text-xs text-[var(--driftwood)] leading-relaxed">
            <p>
              Assumes even pacing per turn and no handoff time. Partial laps aren't
              counted (matching the official lap count). 400 m track. Baseline is your
              63-lap solo result from August 30, 2025.
            </p>
          </div>
          <div className="mt-6 flex items-center justify-center gap-2 text-sm font-bold text-[var(--hibiscus)]">
            <Hibiscus size={18} />
            <span className="italic f-display">Ohana means family</span>
            <Hibiscus size={18} />
          </div>
        </div>
      </div>
    </>
  );
}

function Hibiscus({ size = 24 }) {
  return (
    <svg width={size} height={size} viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg">
      <g>
        {[0, 72, 144, 216, 288].map((angle, i) => (
          <ellipse
            key={i}
            cx="32"
            cy="20"
            rx="11"
            ry="16"
            fill="#e85a7a"
            opacity="0.92"
            transform={`rotate(${angle} 32 32)`}
          />
        ))}
        <circle cx="32" cy="32" r="6" fill="#f5b342" />
        <circle cx="32" cy="32" r="2.5" fill="#c43960" />
      </g>
    </svg>
  );
}

function Stat({ label, value, tone }) {
  const bgClass = tone === 'ocean' ? 'bg-[var(--ocean-soft)]' : 'bg-[var(--hibiscus-soft)]';
  const labelClass = tone === 'ocean' ? 'text-[var(--ocean-deep)]' : 'text-[var(--hibiscus-deep)]';
  const valueClass = 'text-[var(--ink)]';
  return (
    <div className={`${bgClass} rounded-2xl p-3.5`}>
      <div className={`text-xs font-bold ${labelClass}`}>{label}</div>
      <div className={`text-xl font-bold mt-1 ${valueClass}`}>{value}</div>
    </div>
  );
}

function Section({ title, children }) {
  return (
    <div>
      <h2 className="f-display text-lg font-bold text-[var(--ink)] mb-3">{title}</h2>
      <div className="space-y-3">{children}</div>
    </div>
  );
}

function Stepper({ label, value, onChange, min, max, tone = 'ocean' }) {
  const valColor = tone === 'ocean' ? 'text-[var(--ocean-deep)]' : 'text-[var(--hibiscus-deep)]';
  const btnActive = tone === 'ocean' ? 'active:bg-[var(--ocean-soft)]' : 'active:bg-[var(--hibiscus-soft)]';
  return (
    <div className="soft-card p-4 flex items-center justify-between">
      <div className="text-base font-semibold text-[var(--ink)]">{label}</div>
      <div className="flex items-center gap-2">
        <button
          onClick={() => onChange(Math.max(min, value - 1))}
          className={`w-11 h-11 rounded-full bg-[var(--sand)] ${btnActive} text-[var(--ink)] text-2xl font-bold flex items-center justify-center leading-none`}
          aria-label="Decrease"
        >
          −
        </button>
        <div className={`text-3xl font-black w-12 text-center f-display ${valColor}`}>{value}</div>
        <button
          onClick={() => onChange(Math.min(max, value + 1))}
          className={`w-11 h-11 rounded-full bg-[var(--sand)] ${btnActive} text-[var(--ink)] text-2xl font-bold flex items-center justify-center leading-none`}
          aria-label="Increase"
        >
          +
        </button>
      </div>
    </div>
  );
}

function Slider({ value, onChange, min, max, step = 1, display, sub, tone = 'ocean' }) {
  const accentColor = tone === 'ocean' ? 'text-[var(--ocean-deep)]' : 'text-[var(--hibiscus-deep)]';
  return (
    <div className="soft-card p-4">
      <div className="flex justify-between items-baseline mb-3 gap-3">
        <div className={`text-2xl font-bold f-display ${accentColor}`}>{display}</div>
        {sub && <div className="text-xs text-[var(--driftwood)] f-mono text-right">{sub}</div>}
      </div>
      <input
        type="range"
        className={tone === 'hibiscus' ? 'hib' : ''}
        min={min}
        max={max}
        step={step}
        value={value}
        onChange={(e) => onChange(parseInt(e.target.value))}
      />
    </div>
  );
}
