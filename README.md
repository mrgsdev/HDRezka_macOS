<p align="center">
  <img src="docs/screenshots/banner.jpg" alt="REZKA" width="100%">
</p>

<h1 align="center">REZKA: HDrezka для macOS</h1>

<p align="center">
  Неофициальный клиент HDrezka для Mac: фильмы, сериалы, мультфильмы, аниме и шоу.<br>
  Всё с сайта и дополнительные возможности.
</p>

<p align="center">
  <a href="https://github.com/mrgsdev/HDRezka_macOS/releases/latest"><img alt="Скачать" src="https://img.shields.io/github/v/release/mrgsdev/HDRezka_macOS?label=%D0%A1%D0%BA%D0%B0%D1%87%D0%B0%D1%82%D1%8C&style=for-the-badge&color=E50914"></a>
</p>

<p align="center">
  <img alt="macOS 15+" src="https://img.shields.io/badge/macOS-15%2B-000000?logo=apple&logoColor=white">
  <a href="https://github.com/mrgsdev/HDRezka_macOS/releases"><img alt="Скачивания" src="https://img.shields.io/github/downloads/mrgsdev/HDRezka_macOS/total?label=%D1%81%D0%BA%D0%B0%D1%87%D0%B8%D0%B2%D0%B0%D0%BD%D0%B8%D0%B9&color=6E56CF"></a>
  <img alt="Русский и English" src="https://img.shields.io/badge/%D1%8F%D0%B7%D1%8B%D0%BA-RU%20%7C%20EN-555555">
  <img alt="MIT" src="https://img.shields.io/badge/license-MIT-3DA639">
</p>

<p align="center">
  📬 <a href="mailto:mrgsdev@gmail.com">mrgsdev@gmail.com</a> &nbsp;·&nbsp;
  💬 <a href="https://t.me/rezkamovie?direct">Написать автору в Telegram</a> &nbsp;·&nbsp;
  📺 <a href="https://github.com/mrgsdev/HDRezka_Apple_TV">Версия для Apple TV</a>
</p>

> **У вас macOS 12 Monterey, macOS 13 Ventura или macOS 14 Sonoma?** Скачайте
> [REZKA для macOS 12, 13 и 14](https://github.com/mrgsdev/REZKA_macOS_12/releases/latest). Версия с этой страницы
> работает только на macOS 15 Sequoia и новее.

---

## Коротко

**С сайта:** каталоги, подборки, поиск, отзывы, закладки и «Продолжить просмотр». Закладки и прогресс
те же, что в вашем аккаунте.

**Дополнительно в приложении:**

- [свой плеер](#️-плеер) со сменой озвучки во время просмотра
- [виджет «Скоро выйдет»](#-виджет-скоро-выйдет) с новыми сериями
- [«Что посмотреть?»](#-что-посмотреть), если не можете выбрать фильм
- [итоги](#-итоги), [достижения](#-достижения) и [кинопаспорт](#-кинопаспорт)
- [детский режим](#-детский-режим) с PIN-кодом
- [четыре дизайна](#-четыре-дизайна), два из них берегут батарею

## Что нового

**2.2**

- [Формат видео](#️-плеер) на выбор: MP4 или HLS. HLS загружается короткими частями, попробуйте его, если видео плохо
  грузится. Если HLS не откроется или зависнет, плеер сам вернётся к MP4.
- Если видео не запустилось, «Закрыть» закрывает и окно плеера: раньше оно оставалось пустым.
- Смена качества, пока видео ещё загружается, больше не начинает его с начала.

**2.1**

- [Субтитры](#️-плеер): полный список в любой озвучке, форсированные отдельно от полных, два языка сразу. Можно
  выбрать размер и фон и сдвинуть строки, если они спешат или отстают.
- Окно плеера одно: новый фильм открывается в нём же вместо прежнего.
- Меню по правому клику на постере: добавить в закладки, скопировать ссылку, а в «Анонсах» и «В ожидании»
  ещё и напомнить о выходе.

**2.0.1**

- Новый [экран входа](#-вход-и-зеркала). Зеркало вводится одним названием сайта, без `https://`, а «Забыли
  пароль?» показывает почту для восстановления с кнопкой «Скопировать».
- Около 30 исправлений: в плеере, на главной, в поиске, закладках, карточке и детском режиме.

**2.0**

- [REZKA Player](#️-плеер): свой плеер вместо системного. Прежний можно вернуть в «Настройках → Плеер».
- [Отзывы](#-отзывы) можно писать прямо из приложения, если включить это в настройках.

Изменения всех версий: [Releases](https://github.com/mrgsdev/HDRezka_macOS/releases).

## Содержание

- [Что есть на сайте и в приложении](#что-есть-на-сайте-и-в-приложении)
- [Дополнительные возможности приложения](#дополнительные-возможности-приложения)
- [Установка](#установка)
- [Для разработчиков](#для-разработчиков)
- [Благодарности](#благодарности) · [Лицензия](#лицензия) · [Отказ от ответственности](#отказ-от-ответственности)

---

## Что есть на сайте и в приложении

### 🏠 Главная

«Продолжить просмотр» с сайта, новинки, популярное и «Сейчас смотрят».

<p align="center">
  <img src="docs/screenshots/home.webp" alt="Главная" width="90%">
</p>

### 🎬 Каталог, жанры и «Лучшие»

Фильмы, сериалы, мультфильмы и аниме по жанрам и студиям, популярные, новые и «Лучшие» за любой год.

<p align="center">
  <img src="docs/screenshots/catalog.webp" alt="Фильмы" width="90%">
</p>

<details>
<summary>Сериалы, мультфильмы и аниме</summary>

<p align="center">
  <img src="docs/screenshots/catalog-series.webp" alt="Сериалы" width="49%">
  <img src="docs/screenshots/catalog-cartoons.webp" alt="Мультфильмы" width="49%">
  <img src="docs/screenshots/catalog-anime.webp" alt="Аниме" width="49%">
</p>

</details>

### 🎤 Передачи и шоу

Телешоу, концерты и юмор.

<p align="center">
  <img src="docs/screenshots/shows.webp" alt="Передачи и шоу" width="90%">
</p>

### 🗂 Подборки и анонсы

Все подборки сайта и анонсы.

<p align="center">
  <img src="docs/screenshots/collections.webp" alt="Подборки" width="90%">
</p>

### 🔍 Поиск

По фильмам, сериалам, мультфильмам и аниме: ⌘F.

<p align="center">
  <img src="docs/screenshots/search.webp" alt="Поиск" width="90%">
</p>

### 🎞 Карточка фильма

Рейтинги IMDb и Кинопоиска, оценка звёздами, выбор озвучки, трейлер, закладки, режиссёры и актёры.

<p align="center">
  <img src="docs/screenshots/details.webp" alt="Карточка фильма" width="90%">
</p>

### 📺 Сериалы: сезоны, серии и график выхода

Кнопка «Смотреть» продолжает с той серии, на которой вы остановились. График показывает, когда выйдут
следующие, а отметки «Просмотрено» синхронизируются с сайтом.

<p align="center">
  <img src="docs/screenshots/details-series.webp" alt="Карточка сериала" width="49%">
  <img src="docs/screenshots/episodes.webp" alt="Серии и график выхода" width="49%">
</p>

### 💬 Отзывы

Отзывы с ответами и скрытыми спойлерами. Чтобы писать свои, включите это в «Настройках → Основные».
Сайт показывает новые отзывы после проверки модераторами.

<p align="center">
  <img src="docs/screenshots/comments.webp" alt="Отзывы" width="90%">
</p>

### 🎭 Актёры и режиссёры

Коротко о человеке и все его фильмы и сериалы на сайте.

<p align="center">
  <img src="docs/screenshots/person.webp" alt="Страница актёра" width="90%">
</p>

### 🔖 Закладки

Ваши папки с сайта. Их можно создавать, переименовывать и удалять, а фильмы переносить из одной в другую.

<p align="center">
  <img src="docs/screenshots/bookmarks.webp" alt="Закладки" width="90%">
</p>

### 🔐 Вход и зеркала

Войдите с аккаунтом HDrezka. Зеркало можно сменить ещё до входа: нажмите «Изменить» под формой и введите
название сайта, например `rezka.fi`. «Найти рабочее зеркало» в настройках проверит известные адреса.

<p align="center">
  <img src="docs/screenshots/login.webp" alt="Экран входа" width="90%">
</p>

---

## Дополнительные возможности приложения

Этих функций на самом HDrezka нет.

### 🎨 Четыре дизайна

Выбрать можно в «Настройках → Оформление».

- **Кинозал**: основной, с плавными переходами.
- **Классика**: как в версии для Apple TV.
- **Эко**: для работы от батареи, без анимации. В замере потратил примерно на 40% меньше энергии, чем «Кинозал».
- **Минимум**: только текст, без картинок и анимации. Потратил примерно вдвое меньше.

**Главная**

| Кинозал | Классика |
| --- | --- |
| <img src="docs/screenshots/design-cinema.webp" alt="Кинозал: главная"> | <img src="docs/screenshots/design-classic.webp" alt="Классика: главная"> |
| **Эко** | **Минимум** |
| <img src="docs/screenshots/design-eco.webp" alt="Эко: главная"> | <img src="docs/screenshots/design-minimal.webp" alt="Минимум: главная"> |

**Карточка фильма**

| Кинозал | Классика |
| --- | --- |
| <img src="docs/screenshots/design-cinema-details.webp" alt="Кинозал: карточка фильма"> | <img src="docs/screenshots/design-classic-details.webp" alt="Классика: карточка фильма"> |
| **Эко** | **Минимум** |
| <img src="docs/screenshots/design-eco-details.webp" alt="Эко: карточка фильма"> | <img src="docs/screenshots/design-minimal-details.webp" alt="Минимум: карточка фильма"> |

<details>
<summary>Итоги и плеер в четырёх дизайнах</summary>

**Итоги**

| Кинозал | Классика |
| --- | --- |
| <img src="docs/screenshots/design-cinema-stats.webp" alt="Кинозал: итоги"> | <img src="docs/screenshots/design-classic-stats.webp" alt="Классика: итоги"> |
| **Эко** | **Минимум** |
| <img src="docs/screenshots/design-eco-stats.webp" alt="Эко: итоги"> | <img src="docs/screenshots/design-minimal-stats.webp" alt="Минимум: итоги"> |

**Плеер**

| Кинозал | Классика |
| --- | --- |
| <img src="docs/screenshots/design-cinema-player.webp" alt="Кинозал: плеер"> | <img src="docs/screenshots/design-classic-player.webp" alt="Классика: плеер"> |
| **Эко** | **Минимум** |
| <img src="docs/screenshots/design-eco-player.webp" alt="Эко: плеер"> | <img src="docs/screenshots/design-minimal-player.webp" alt="Минимум: плеер"> |

</details>

<p align="center"><img src="docs/screenshots/settings.webp" alt="Выбор дизайна в настройках" width="60%"></p>

### 📅 Виджет «Скоро выйдет»

Новые и ближайшие серии ваших сериалов прямо на рабочем столе. Нажмите на сериал, и REZKA откроет его
страницу. Новые серии появляются в виджете, пока приложение открыто.

Как добавить: правый клик по рабочему столу → «Изменить виджеты» → REZKA.

<p align="center">
  <img src="docs/screenshots/widget.webp" alt="Виджет «Скоро выйдет» в трёх размерах" width="90%">
</p>

Ждёте премьеру? Нажмите «Напомнить о выходе» на странице фильма, и он тоже появится в виджете.

<p align="center">
  <img src="docs/screenshots/remind.webp" alt="Напомнить о выходе" width="90%">
</p>

### 🎲 Что посмотреть?

Приложение выберет фильм за вас: раскрутите барабан с постерами или сотрите скретч-карту. Можно задать
раздел, жанры, страны, годы и рейтинг IMDb.

<p align="center">
  <img src="docs/screenshots/roulette.webp" alt="Барабан" width="49%">
  <img src="docs/screenshots/roulette-scratch.webp" alt="Скретч-карта" width="49%">
</p>

### 💡 Карточка на постере

Наведите на метку «Фильм» или «Сериал», и рядом появятся описание, рейтинги и актёры.

<p align="center">
  <img src="docs/screenshots/poster-card.webp" alt="Карточка на постере" width="90%">
</p>

### 📊 Итоги

Сколько вы посмотрели за месяц, год и всё время, любимые жанры и озвучки, цель на год. Считается только
просмотр в REZKA на этом Mac, и хранятся Итоги только на нём. Перенести их на другой Mac можно через
«Экспорт и импорт».

<p align="center">
  <img src="docs/screenshots/stats.webp" alt="Итоги за месяц" width="49%">
  <img src="docs/screenshots/stats-all-time.webp" alt="Итоги за всё время" width="49%">
</p>

### 🏅 Достижения

62 медали за то, что и сколько вы смотрите.

<p align="center">
  <img src="docs/screenshots/achievements.webp" alt="Достижения" width="90%">
</p>

### 🌍 Кинопаспорт

Штампы стран, чьи фильмы и сериалы вы смотрели.

<p align="center">
  <img src="docs/screenshots/passport.webp" alt="Кинопаспорт" width="90%">
</p>

### 🧒 Детский режим

Скрывает отзывы и всё, что старше выбранного возраста: 0+, 6+, 12+ или 16+. Изменить или выключить его
можно только с PIN-кодом. Запишите код восстановления: он показывается один раз и поможет, если PIN забыт.

<p align="center">
  <img src="docs/screenshots/kids.webp" alt="Детский режим" width="90%">
</p>

<p align="center">
  <img src="docs/screenshots/kids-age.webp" alt="Выбор возраста" width="49%">
  <img src="docs/screenshots/kids-settings.webp" alt="Настройки детского режима" width="49%">
</p>

### 👋 Знакомство с приложением

Рассказ о возможностях REZKA при первом запуске. Открыть снова: «Справка → Знакомство с REZKA».

<p align="center">
  <img src="docs/screenshots/tour.webp" alt="Знакомство с приложением" width="90%">
</p>

### ▶️ Плеер

- Озвучка, субтитры, качество и скорость меняются во время просмотра, видео продолжается с того же места.
- Субтитры видны все, какая бы озвучка ни играла. Можно включить сразу два языка: один снизу, другой сверху.
- Размер, фон и сдвиг субтитров меняются в их списке: «Вид и сдвиг…».
- Видно, сколько осталось и во сколько закончится фильм.
- Есть «Следующая серия», картинка в картинке и AirPlay.
- «Изменить масштаб» убирает чёрные полосы.
- Место остановки сохраняется на сайте.
- Если картинка застывает, а звук идёт, включите в настройках «Восстанавливать застывшее видео».
- Видео плохо грузится? Попробуйте другой формат в «Настройках → Плеер»: HLS загружается короткими частями.
  Если он не откроется или зависнет, плеер сам вернётся к MP4.
- Привычнее плеер macOS? Выберите «Системный» в «Настройках → Плеер».

<p align="center">
  <img src="docs/screenshots/player.webp" alt="REZKA Player: качество и скорость" width="90%">
  <img src="docs/screenshots/player-audio.webp" alt="Озвучка и субтитры" width="49%">
  <img src="docs/screenshots/player-seek.webp" alt="Перемотка стрелками" width="49%">
  <img src="docs/screenshots/settings-player.webp" alt="Выбор плеера в настройках" width="60%">
</p>

### ⌨️ Горячие клавиши

Полный список есть в меню «Справка» (⌘/).

<p align="center"><img src="docs/screenshots/shortcuts.webp" alt="Горячие клавиши" width="80%"></p>

<details>
<summary>Список текстом</summary>

| Клавиши | Действие |
| --- | --- |
| ⌘0 | Главное окно (открывает снова, если его закрыли) |
| ⌘1 | Главная |
| ⌘2, ⌘3, ⌘4, ⌘5 | Фильмы, Сериалы, Мультфильмы, Аниме |
| ⌘6 / ⌘7 | Подборки / Закладки |
| ⌘8 / ⌘9 | Что посмотреть? / Итоги |
| ⌘F | Поиск |
| ⌘R | Обновить главную |
| ⌘, | Настройки |
| ↩ | Смотреть или продолжить в карточке |
| Пробел | Пауза и воспроизведение в плеере |
| ← → | Перемотка на 10 секунд назад или вперёд |
| ↑ ↓ | Громче или тише |
| M | Выключить или включить звук |
| ⇧⌘N | Следующая серия |
| ⌥⌘← / ⌥⌘→ | Субтитры раньше или позже |
| F, ⌃⌘F | Плеер на весь экран |
| Z | Изменить масштаб: без чёрных полос или кадр целиком |
| Esc | Закрыть панель плеера или выйти из полного экрана |
| ⌘W | Закрыть плеер (позиция сохраняется) |
| ⌘/ | Все горячие клавиши |

</details>

### 🔄 Обновление и другие версии

REZKA сама сообщает о новой версии и ставит её одной кнопкой. Вернуться к прошлой можно через
«Другие версии…» в настройках.

<p align="center"><img src="docs/screenshots/versions.webp" alt="Другие версии" width="60%"></p>

### ⚙️ Настройки, тема и язык

Светлая, тёмная или системная тема, русский или английский язык, разделы бокового меню и их порядок,
качество видео по умолчанию, очистка кэша.

---

## Установка

1. Скачайте `REZKA-<версия>.dmg` со страницы [Releases](https://github.com/mrgsdev/HDRezka_macOS/releases/latest),
   откройте его и перетащите **REZKA** на папку «Программы» в том же окне.
2. Приложение не нотарифицировано Apple, поэтому при первом запуске macOS его не откроет. Откройте
   «Системные настройки → Конфиденциальность и безопасность», внизу нажмите «Всё равно открыть» у REZKA
   и подтвердите паролем. Или одной командой в Терминале:

   ```bash
   xattr -dr com.apple.quarantine /Applications/REZKA.app
   ```

Дальше REZKA обновляется сама.

## Для разработчиков

<details>
<summary><b>Сборка из исходников</b></summary>

Нужен Xcode 26+, macOS 15+.

```bash
open REZKA.xcodeproj
```

Swift Package SwiftSoup подтянется автоматически.

1. Xcode → Settings → Accounts: добавить Apple ID (подойдёт бесплатный Personal Team).
2. Targets **REZKA** и **REZKAWidgets** → Signing & Capabilities: выбрать свой Team. Если Xcode ругается
   на Bundle ID, поменять его на любой свой, например `com.<имя>.hdrezkamac` и `com.<имя>.hdrezkamac.widgets`.
3. Приложение и виджет делят папку App Group с ID вида `<Team ID>.com.mrgsdev.hdrezkamac`. Со своим Team
   замените Team ID в `Config/REZKA.entitlements`, `Config/REZKAWidgets.entitlements` и
   `SharedContainer.groupIdentifier` в `WidgetShared/UpcomingSnapshot.swift`, иначе виджет не увидит данных.
4. Нажать Run (⌘R).

Чтобы положить приложение в «Программы», соберите Release и скопируйте его:

```bash
./scripts/make-release.sh
```

```bash
cp -R build/Build/Products/Release/REZKA.app /Applications/
```

Если после пересборки macOS спросит доступ к связке ключей, нажмите «Всегда разрешать»: там хранится
сессия сайта.

</details>

<details>
<summary><b>Выпуск новой версии</b></summary>

1. Project **REZKA** → Build Settings: поднять **Marketing Version** (например, `2.0`) и **Current Project
   Version** (`2`). Они заданы на уровне проекта и общие для приложения и виджета: не меняйте их в Target →
   General, там Xcode запишет версию только приложению, и у виджета она разойдётся.
2. Собрать файлы для релиза, появятся `build/REZKA-<версия>.dmg` и `build/REZKA-<версия>.zip`:

   ```bash
   ./scripts/make-release.sh
   ```

3. GitHub → Releases → Draft a new release: тег `v<версия>` (например, `v2.0`), название `REZKA 2.0`,
   в описании список изменений (его пользователи увидят под «Что нового»), приложить оба файла из шага 2,
   Publish. `.dmg` нужен для скачивания, `.zip` для обновления из приложения: читать подключённый образ
   macOS разрешает только с согласия пользователя, поэтому новая версия ставится из zip.

Приложение берёт последний опубликованный релиз, черновики и pre-release до пользователей не доходят,
и ими удобно проверить обновление на себе. Подписывать новую версию нужно тем же сертификатом, иначе REZKA
откажется её ставить.

</details>

<details>
<summary><b>Структура проекта</b></summary>

```
REZKA/
  App/          точка входа, окна главного экрана и плеера, меню и горячие клавиши, выбранный дизайн
                (DesignVersion), боковое меню, язык и тема
  Shared/       общий с версией для Apple TV код:
    Core/         зеркало, меню сайта (жанры), cookies в Keychain, сессия, прогресс просмотра,
                  график сериалов и «Напомнить о выходе» для виджета
    Network/      RezkaClient: все запросы к сайту
    Parsing/      HTML-парсер (SwiftSoup), декодер ссылок на видео, WebVTT
    Models/       модели данных сайта
  ViewModels/   данные экранов: главная, подборки, закладки, карточка, рулетка, пагинация
  Features/     экраны: Main, Home, Catalog, Collections, Search, Roulette, Stats, Bookmarks, Details,
                Person, Player, Parental, Onboarding, Auth, Settings, Help, Updates
  UI/           общие компоненты и дизайны: цвета и размеры «Кинозала» (Theme), кнопки и чипы (Styles),
                заготовки загрузки (Loading), постеры, метки, полки и сетка (Components), их вид
                в «Классике» (ClassicComponents), неподвижность «Эко» (Eco), списки «Минимума» (TextLayout)
  Localizable.xcstrings  строки интерфейса: русский (исходный) и английский
REZKAWidgets/   расширение с виджетом «Скоро выйдет»: только рисует готовый список, на сайт не ходит
WidgetShared/   общее для приложения и виджета: формат списка, папка App Group, ссылки hdrezkamac://
Config/         Info.plist и права приложения и виджета
scripts/        make-release.sh: сборка .dmg и .zip для релиза
```

Все CSS-селекторы собраны в `REZKA/Shared/Parsing/RezkaParser.swift`: если сайт поменяет вёрстку, править
нужно там. Сеть, парсер и модели общие с [HDRezka_Apple_TV](https://github.com/mrgsdev/HDRezka_Apple_TV)
(там они лежат прямо в `HDrezkaTV`), так что исправления стоит переносить в оба проекта.

</details>

<details>
<summary><b>Отладка</b></summary>

- Запросы к сайту пишутся в системный лог (путь, статус, размер и время, без cookies):
  `log stream --predicate 'subsystem == "com.mrgsdev.hdrezkamac"'`
- Аргументы запуска (Scheme → Run → Arguments):
  - `-disableRemoteProgress YES`: не отправлять позицию просмотра на сайт (для тестов);
  - `-dumpHTTP YES` (Debug): сохранять ответы сайта в `~/Library/Caches/http-debug` для проверки парсера;
  - `-updateFeedURL file:///путь/feed.json` (Debug): брать «последний релиз» из локального JSON в формате
    GitHub API вместо GitHub, чтобы проверить окно обновления и установку без публикации релиза.
- Виджет читает список и постеры из `~/Library/Group Containers/<Team ID>.com.mrgsdev.hdrezkamac/`
  (`upcoming.json` и `Posters/`). Пишет их приложение: при запуске, при возвращении в него и раз в 3 часа.
  Ссылку из виджета можно проверить так: `open "hdrezkamac://title?path=/series/..."`.
- Сайт подвисает на пачках параллельных запросов, поэтому `RezkaClient` пускает не больше 3 одновременно.
- Премиум-качества («1080p Ultra») для бесплатного аккаунта отдаются минутным тизером, поэтому по умолчанию
  они не выбираются.
- Пустой список сайт отдаёт обычной страницей со статусом 404, и приложение показывает его как пустой,
  а не как ошибку.

</details>

## Благодарности

Разбор API и идеи взяты из открытых проектов
[rezka-payer](https://github.com/Agnidia/rezka-payer) и
[hdrezka-swiftui](https://github.com/voidboost/hdrezka-swiftui) (MIT).

## Лицензия

[MIT](LICENSE). Лицензии открытых библиотек есть в приложении: «Справка → Отказ от ответственности и лицензии».

## Отказ от ответственности

* Эта программа предоставляется «как есть».
* Проект не связан с HDrezka и не является его официальным клиентом.
* Автор не поощряет какую-либо незаконную деятельность.
* Используйте её исключительно на свой страх и риск и соблюдайте законы своей страны.
* Также рекомендуется ознакомиться с [правилами сайта](https://rezka.ag/rules/).
