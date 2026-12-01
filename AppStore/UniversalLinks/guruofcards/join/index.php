<?php
declare(strict_types=1);

header('Cache-Control: no-store');
header('X-Robots-Tag: noindex, nofollow');
header('Referrer-Policy: no-referrer');
$path = parse_url($_SERVER['REQUEST_URI'] ?? '/', PHP_URL_PATH);
if (!is_string($path) || !preg_match('~^/apps/preferans/join/([A-Za-z0-9]{4,12})/?$~D', $path, $match)) {
    http_response_code(404);
    echo 'Invalid Preferans invitation.';
    exit;
}
$code = strtoupper($match[1]);
$lang = strtolower(substr($_SERVER['HTTP_ACCEPT_LANGUAGE'] ?? 'en', 0, 2));
$messages = [
    'en' => ['Join a Preferans table', 'Room code', 'Open Preferans',
        'New to Preferans? Install the game, then tap the original invitation again or paste the code in Play online → Find a table.',
        'Install from the App Store', 'Copy code', 'Copied', 'Select and copy the code above.',
        'If the button doesn’t open the game from your messenger, open this page in Safari.'],
    'uk' => ['Приєднатися до столу', 'Код кімнати', 'Відкрити Преферанс',
        'Ще немає Преферансу? Установіть гру, а потім знову натисніть посилання в повідомленні або вставте код у «Гра в мережі → Знайти стіл».',
        'Установити з App Store', 'Скопіювати код', 'Скопійовано', 'Виділіть і скопіюйте код вище.',
        'Якщо кнопка не відкриває гру з месенджера, відкрийте цю сторінку в Safari.'],
    'ru' => ['Присоединиться к столу', 'Код комнаты', 'Открыть Преферанс',
        'Ещё нет Преферанса? Установите игру, затем снова нажмите ссылку в сообщении или вставьте код в разделе «Игра по сети → Найти стол».',
        'Установить из App Store', 'Скопировать код', 'Скопировано', 'Выделите и скопируйте код выше.',
        'Если кнопка не открывает игру из мессенджера, откройте эту страницу в Safari.'],
];
if (!isset($messages[$lang])) {
    $lang = 'en';
}
[$title, $label, $open, $hint, $install, $copy, $copied, $copyManual, $browserHint] = $messages[$lang];
function html(string $text): string
{
    return htmlspecialchars($text, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}
?>
<!doctype html>
<html lang="<?= html($lang) ?>">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">
<meta name="apple-itunes-app" content="app-id=6763581975, app-argument=https://guruofcards.com/apps/preferans/join/<?= html($code) ?>">
<title><?= html($title) ?> | Guru of Cards</title>
<style>
  :root{color-scheme:dark;background:#0e201b;color:#f4f0df;font-family:Georgia,serif}
  body{min-height:100svh;margin:0;display:grid;place-items:center;background:radial-gradient(ellipse at 50% 15%,#24473a,transparent 64%)}
  main{width:min(25rem,calc(100% - 4rem));padding:2rem 1.25rem;text-align:center}
  h1{font-size:clamp(1.8rem,7vw,2.5rem);margin:.45em 0 1em}
  .brand{color:#e8c97e;font:600 .82rem/1.4 system-ui,sans-serif;letter-spacing:.13em;text-transform:uppercase}
  p,a,button{font:1rem/1.5 system-ui,sans-serif}
  .code{display:block;letter-spacing:.14em;font:bold 1.8rem/1.6 ui-monospace,monospace;user-select:all;overflow-wrap:anywhere}
  a{color:#ebd49b;text-decoration:none}
  .actions{display:grid;gap:.65rem;margin-top:1.25rem}
  .action{padding:.68em;border:1px solid #e8c97e;border-radius:1em;font-weight:700}
  .open{background:#ecd28f;color:#182a21}
  .copy{margin-top:.4rem;padding:.4em .8em;border:0;border-radius:.7em;background:#2c4c3e;color:#f4f0df;cursor:pointer}
  .hint{color:#d0d9cd;margin-top:1.35em}
  .browser{font-size:.875rem}
  #copy-result:empty{display:none}
</style>
<main>
  <div class="brand">Guru of Cards</div>
  <h1><?= html($title) ?></h1>
  <p><?= html($label) ?></p>
  <strong class="code" id="room-code"><?= html($code) ?></strong>
  <button class="copy" id="copy-code" data-copied="<?= html($copied) ?>" data-manual="<?= html($copyManual) ?>" type="button" hidden><?= html($copy) ?></button>
  <p id="copy-result" role="status"></p>
  <div class="actions">
    <a class="action open" href="com.mixandmatch.preferans://table/join/<?= html($code) ?>"><?= html($open) ?></a>
    <a class="action" rel="noreferrer" href="https://apps.apple.com/app/id6763581975"><?= html($install) ?></a>
  </div>
  <p class="hint"><?= html($hint) ?></p>
  <p class="hint browser"><?= html($browserHint) ?></p>
</main>
<script>
  const copy = document.getElementById('copy-code');
  if (navigator.clipboard && navigator.clipboard.writeText) {
    copy.hidden = false;
    copy.addEventListener('click', async () => {
      const code = document.getElementById('room-code');
      const result = document.getElementById('copy-result');
      try {
        await navigator.clipboard.writeText(code.textContent);
        result.textContent = copy.dataset.copied;
      } catch {
        const range = document.createRange();
        range.selectNodeContents(code);
        const selection = window.getSelection();
        if (selection) {
          selection.removeAllRanges();
          selection.addRange(range);
        }
        result.textContent = copy.dataset.manual;
      }
    });
  }
</script>
</html>
