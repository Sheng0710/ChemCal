const React = require('react');
const { renderToStaticMarkup } = require('react-dom/server');
const sharp = require('sharp');
const md = require('react-icons/md');
const fs = require('fs');
const names = ['MdFunctions','MdStraighten','MdLibraryBooks','MdWifiOff','MdDownload','MdTouchApp',
  'MdVerifiedUser','MdInstallMobile','MdSearch','MdStar','MdMoreVert','MdAdd','MdEdit','MdScience',
  'MdThermostat','MdShare','MdHistory','MdBackup','MdLightbulb','MdWarningAmber','MdCheckCircle',
  'MdCalculate','MdSecurity','MdBolt','MdBookmarkAdd','MdHelpOutline','MdBatteryChargingFull','MdLock'];
(async () => {
  fs.mkdirSync('icons', { recursive: true });
  for (const n of names) {
    const C = md[n];
    if (!C) { console.log('missing', n); continue; }
    for (const [tag, color] of [['w', '#FFFFFF'], ['t', '#00897B']]) {
      const svg = renderToStaticMarkup(React.createElement(C, { size: 256, color }));
      await sharp(Buffer.from(svg)).png().toFile(`icons/${n}_${tag}.png`);
    }
  }
  console.log('icons done');
})();
