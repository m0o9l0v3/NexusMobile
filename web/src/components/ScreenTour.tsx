/**
 * トップの画面紹介。実際の画面を Apple 公式の枠（iPhone 17 Pro・ディープブルー）にはめ込んだ画像を、下の項目で切り替える。
 * 画面はライトの1組だけ。自動では切り替えない（読んでいる途中で画面が変わらないようにする）。
 */
import { useRef, useState, type KeyboardEvent } from 'react';

const screens = [
  { id: 'map', label: 'マップ', caption: '建物の場所と名前を、地図で確かめられます。' },
  { id: 'spot', label: '建物の詳細', caption: '建物を選ぶと、何をする場所かが分かります。' },
  { id: 'route', label: '道順', caption: '建物の入口までの道順と、歩く時間の目安を出します。' },
  { id: 'guidance', label: '案内', caption: '受付や交通、困ったときの案内は、通信がなくても読めます。' },
];

export function ScreenTour({ className = '' }: { className?: string }) {
  const [active, setActive] = useState(0);
  const tabs = useRef<(HTMLButtonElement | null)[]>([]);

  const onKeyDown = (e: KeyboardEvent) => {
    const last = screens.length - 1;
    const next =
      e.key === 'ArrowRight' ? (active === last ? 0 : active + 1)
      : e.key === 'ArrowLeft' ? (active === 0 ? last : active - 1)
      : e.key === 'Home' ? 0
      : e.key === 'End' ? last
      : null;
    if (next === null) return;
    e.preventDefault();
    setActive(next);
    tabs.current[next]?.focus();
  };

  return (
    <div className={className}>
      <div id="screen-panel" role="tabpanel" aria-labelledby={`screen-tab-${screens[active].id}`} className="flex justify-center pt-6 md:pt-0">
        {/* 画像は重ねて置き、選んだ1枚だけを見せる（切り替えのたびに読み込みを待たせない） */}
        <div className="grid">
          {screens.map((s, i) => (
            <img
              key={s.id}
              src={`/app-shots/${s.id}.webp`}
              alt={`Nexus の${s.label}の画面`}
              width={582}
              height={1200}
              className={`col-start-1 row-start-1 h-auto w-[190px] drop-shadow-[0_20px_30px_rgba(14,14,14,0.18)] md:h-[560px] md:w-auto ${i === active ? '' : 'invisible'}`}
            />
          ))}
        </div>
      </div>
      <div role="tablist" aria-label="画面の紹介" onKeyDown={onKeyDown} className="mt-5 grid grid-cols-4 gap-x-1 px-5 md:mt-6 md:px-0">
        {screens.map((s, i) => (
          <button
            key={s.id}
            ref={(el) => {
              tabs.current[i] = el;
            }}
            id={`screen-tab-${s.id}`}
            type="button"
            role="tab"
            aria-selected={i === active}
            aria-controls="screen-panel"
            tabIndex={i === active ? 0 : -1}
            onClick={() => setActive(i)}
            className="min-h-11 border-t-2 border-rule/15 pt-2 text-left text-xs text-muted hover:text-fg aria-selected:border-accent aria-selected:font-bold aria-selected:text-accent lg:text-[13px]"
          >
            <span className="block font-mono text-[11px] tracking-[0.08em]">0{i + 1}</span>
            {s.label}
          </button>
        ))}
      </div>
      <p className="mt-3 min-h-[3.4em] px-5 text-xs leading-[1.7] text-sub md:px-0 md:text-[13px]">{screens[active].caption}</p>
    </div>
  );
}
