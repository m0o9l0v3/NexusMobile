/**
 * トップ＝アプリの告知（#131）。QR の `?code=` もここに着地するが、値は使わず同じ案内を出す。
 * スマホは専用の配置（画面が先・App Store ボタンを下に固定）、PC は2カラム（2026-11-14 利用者決定）。
 */
import { Label, Layout } from '../components/Layout';
import { ScreenTour } from '../components/ScreenTour';
import { mount } from './mount';

const appStoreUrl = 'https://apps.apple.com/jp/app/id6835314645';

// 次回の開催日。アプリで公開している日程を手で書き写す（2026-12-30 利用者決定）。2日目の終了を過ぎたら出さない。
const nextOpenCampus = {
  dates: '2027年3月27日（土）・28日（日）',
  hours: '10:30〜15:00',
  endsAt: '2027-03-28T15:00:00+09:00',
};

const sections = [
  { n: '01', title: '開発状況', body: '機能ごとの進み具合', href: '/development/' },
  { n: '02', title: 'サーバー状況', body: 'サーバーの応答とお知らせ', href: '/status/' },
  { n: '03', title: '技術説明', body: 'Nexus を支える設計と技術', href: '/tech/' },
];

/** App Store へのリンク。Apple 公式のバッジ（日本語版）を加工せずに使う。ライトは黒、ダークは白。 */
function AppStoreLink({ bar = false }: { bar?: boolean }) {
  return (
    <a href={appStoreUrl} className={bar ? 'flex justify-center' : 'inline-block'}>
      <picture>
        <source srcSet="/app-store-badge/ja-white.svg" media="(prefers-color-scheme: dark)" />
        <img src="/app-store-badge/ja-black.svg" alt="App Store からダウンロード" className={bar ? 'h-12 w-auto' : 'h-11 w-auto'} />
      </picture>
    </a>
  );
}

function Top() {
  return (
    <Layout current="top" mobileBottomBar={<AppStoreLink bar />}>
      <section className="flex flex-col pb-10 md:grid md:grid-cols-12 md:gap-6 md:pt-12">
        {/* 画面紹介：スマホでは最初に見せる。PC では右カラム */}
        <ScreenTour className="order-first md:order-last md:col-span-5" />
        <div className="px-5 pt-6 md:col-span-7 md:px-0 md:pt-0">
          <Label>NEXUS / OPEN CAMPUS GUIDE / iOS</Label>
          <h1 className="mt-3 mb-4 text-[44px] font-black leading-[1.05] tracking-[-0.03em] md:mt-6 md:mb-8 md:text-[60px] lg:text-[84px]">
            迷わない
            <br />
            <span className="text-accent">オープン</span>
            <br />
            キャンパス。
          </h1>
          <p className="max-w-[460px] text-sm leading-[1.9] text-sub md:text-[15px] md:leading-[1.95]">
            建物の場所、今日のイベント、学校生活の案内を iPhone で。通信が途切れても地図は描けます。
            <span className="hidden md:inline">その仕組みも、このサイトで公開しています。</span>
          </p>
          {Date.now() < Date.parse(nextOpenCampus.endsAt) && (
            <div className="mt-6 max-w-[460px] border-t border-rule pt-3">
              <Label>次回のオープンキャンパス</Label>
              <p className="mt-2 text-[15px] font-bold leading-[1.7] tabular-nums md:text-lg">
                <span className="inline-block">{nextOpenCampus.dates}</span>{' '}
                <span className="inline-block">{nextOpenCampus.hours}</span>
              </p>
            </div>
          )}
          <div className="mt-8 hidden flex-wrap items-center gap-5 md:flex">
            <AppStoreLink />
            <a href="/tech/" className="text-sm hover:underline">
              技術説明を読む →
            </a>
          </div>
        </div>
      </section>

      <nav aria-label="ほかのページ" className="border-b border-rule md:grid md:grid-cols-12 md:gap-6 md:border-b-0 md:border-t md:pt-5 md:pb-0">
        {sections.map((s) => (
          <a
            key={s.n}
            href={s.href}
            className="group flex items-center gap-3 border-t border-rule px-5 py-[18px] md:col-span-4 md:block md:border-t-0 md:p-0"
          >
            <span className="w-11 text-[22px] font-extrabold tracking-[-0.03em] text-numeral md:block md:w-auto md:text-[40px]">{s.n}</span>
            <span className="flex-1">
              <span className="block text-base font-bold group-hover:text-accent md:mt-1 md:text-lg">{s.title}</span>
              <span className="mt-0.5 block text-xs text-muted md:mt-1.5 md:text-[13px]">{s.body}</span>
            </span>
            <span aria-hidden="true" className="text-lg md:hidden">
              →
            </span>
          </a>
        ))}
      </nav>

    </Layout>
  );
}

mount(<Top />);
