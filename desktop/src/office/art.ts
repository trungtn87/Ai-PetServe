// Hình minh họa tĩnh của giao diện. Không đưa dữ liệu dự án vào SVG.
function svg(width: number, height: number, drawing: string) {
  return 'data:image/svg+xml,' + encodeURIComponent(
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${width} ${height}">${drawing}</svg>`,
  );
}

const z = `
  <defs>
    <linearGradient id="shell" x2=".25" y2="1">
      <stop stop-color="#fff"/><stop offset=".55" stop-color="#eef3ff"/><stop offset="1" stop-color="#aaaefb"/>
    </linearGradient>
    <linearGradient id="face" x2=".35" y2="1">
      <stop stop-color="#393873"/><stop offset="1" stop-color="#141734"/>
    </linearGradient>
  </defs>
  <ellipse cx="112" cy="166" rx="53" ry="6" fill="#1b1654" opacity=".26"/>
  <g transform="rotate(-6 110 90)">
    <g fill="url(#shell)" stroke="#a4b3fb" stroke-width="2">
      <ellipse cx="112" cy="122" rx="36" ry="30"/>
      <ellipse cx="67" cy="130" rx="11" ry="18" transform="rotate(33 67 130)"/>
      <ellipse cx="163" cy="112" rx="12" ry="21" transform="rotate(38 163 112)"/>
      <path d="M52 53 57 15Q58 6 67 10L96 27Q113 25 129 28L160 12Q169 8 170 17L174 56Q188 93 165 106Q146 117 112 117T58 105Q38 92 52 53Z"/>
    </g>
    <path d="M63 38 66 21 82 31M159 38 160 22 143 31" fill="#ac9cfa"/>
    <rect x="56" y="41" width="114" height="64" rx="30" fill="url(#face)" stroke="#898bf4" stroke-width="3"/>
    <path d="M79 51Q91 46 112 47" fill="none" stroke="#8787ff" stroke-linecap="round" stroke-width="3" opacity=".55"/>
    <path d="M88 67v12m48-12v12M105 81q7 8 14 0" fill="none" stroke-linecap="round" stroke="#85ffef" stroke-width="7"/>
    <path d="M77 85h7m58 0h7" stroke="#b387ff" stroke-width="4" stroke-linecap="round"/>
    <path d="M105 125h15l-15 14h15" stroke="#5a4fcf" stroke-width="4" stroke-linejoin="round" fill="none"/>
  </g>`;

export const art = {
  z: svg(224, 180, z),
  sea: svg(200, 118, `
    <ellipse cx="98" cy="104" rx="71" ry="7" fill="#b04b36" opacity=".15"/>
    <circle cx="141" cy="41" r="33" fill="#ffd060" stroke="#fff8db" stroke-width="5"/>
    <path d="M141 10v63m-31-32h63m-54 22 44-44m-44 0 44 44" fill="none" stroke="#fff8db" stroke-width="3"/>
    <g transform="rotate(-13 86 61)">
      <path d="M77 100Q6 57 31 42Q29 28 47 27Q52 13 67 17Q79 5 94 17Q110 11 118 25Q136 22 136 41Q160 55 94 100Z" fill="#ef6a4f" stroke="#bb4839" stroke-width="3"/>
      <path d="M79 95 33 42M79 93 48 27M82 95 67 18M86 97 93 18M91 94 117 26M94 95 135 42" stroke="#ffb791" stroke-width="6" stroke-linecap="round"/>
      <path d="M65 100Q85 83 104 100Z" fill="#ffdeb9" stroke="#b64c3b" stroke-width="3"/>
    </g>
    <path d="M133 98q-15-23 3-34 9 14-3 34m3 0q6-24 30-20-5 21-30 20" fill="#349584"/>
    <circle cx="47" cy="92" r="11" fill="#fff7e7" stroke="#ecc4ae" stroke-width="2"/>`),
  ship: svg(200, 118, `
    <path d="M8 87q1-83 62-45 23 18 43-9 61-60 80 54" fill="#60b2a6" opacity=".28"/>
    <ellipse cx="102" cy="104" rx="87" ry="6" fill="#215c64" opacity=".15"/>
    <g fill="#233953" stroke="#233953" stroke-width="4"><circle cx="53" cy="87" r="19"/><circle cx="152" cy="87" r="19"/></g>
    <path d="M53 87h.1m99 0h.1" stroke="#cff7ee" stroke-width="17" stroke-linecap="round"/>
    <rect x="29" y="23" width="52" height="37" rx="6" fill="#fdac44" stroke="#c88234" stroke-width="2"/>
    <path d="M54 23v15" stroke="#fff3ca" stroke-width="10"/>
    <path d="M51 86H23Q26 56 48 55h36l14 24h15l15-43h10l16 51" fill="none" stroke="#27455a" stroke-width="6" stroke-linejoin="round"/>
    <path d="M24 82q8-28 31-28h29l12 24h17l17-39 14 5-23 45H83L69 75H36Z" fill="#11a493"/>
    <path d="M47 55h41m44-19-9-12h-13" stroke="#233953" stroke-width="8" stroke-linecap="round"/>
    <path d="M127 75q18-25 44-3" fill="none" stroke="#068e7b" stroke-width="8" stroke-linecap="round"/>
    <circle cx="139" cy="36" r="11" fill="#ffdc85" stroke="#1f7778" stroke-width="4"/>
    <path d="M91 20v-4a13 13 0 1 1 26 0q0 11-13 20Z" fill="#fb7657"/><circle cx="104" cy="16" r="5" fill="white"/>`),
  personal: svg(200, 118, `
    <ellipse cx="104" cy="103" rx="75" ry="7" fill="#6350c0" opacity=".18"/>
    <g transform="rotate(-10 90 50)">
      <rect x="47" y="19" width="82" height="83" rx="9" fill="#6050bb"/>
      <rect x="49" y="14" width="79" height="82" rx="8" fill="#fff" stroke="#7b68df" stroke-width="3"/>
      <rect x="44" y="11" width="82" height="80" rx="9" fill="#8d79ed"/>
      <path d="M61 12v78" stroke="#6452c6" stroke-width="4"/>
      <rect x="72" y="28" width="42" height="26" rx="4" fill="#f3f1ff"/>
      <path d="M79 37h26m-26 8h19" stroke="#ac9ff0" stroke-width="3"/>
    </g>
    <path d="M148 74Q112 49 121 30Q146 33 148 74M149 72Q140 15 175 16Q178 54 149 72M150 69Q169 34 191 48Q183 72 150 69" fill="#44ae92"/>
    <path d="M126 66h48l-8 34h-32Z" fill="#fc9d69"/><rect x="122" y="64" width="56" height="10" rx="5" fill="#ffc28b"/>
    <path d="m30 31 3 9 9 3-9 3-3 9-3-9-9-3 9-3z" fill="#ffb635"/>`),
  folder: svg(200, 118, `
    <rect x="39" y="32" width="124" height="68" rx="11" fill="#447ad1"/>
    <rect x="39" y="20" width="56" height="30" rx="9" fill="#447ad1"/>
    <rect x="49" y="38" width="104" height="28" rx="5" fill="white"/>
    <rect x="35" y="49" width="133" height="52" rx="10" fill="#71a7f7"/>
    <path d="M90 75h22m-11-11v22" stroke="white" stroke-width="5" stroke-linecap="round"/>`),
};
