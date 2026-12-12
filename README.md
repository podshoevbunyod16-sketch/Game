# ПЕСЧАНАЯ БУРЯ — Browser RTS

Самостоятельная браузерная стратегия в реальном времени в духе классических base-building RTS. Проект запускается как обычный веб-сайт: **HTML5 + CSS + JavaScript + WebGL / Three.js**. Это не порт C&C Generals и не содержит оригинальных игровых ресурсов EA.

## Только браузер

- Нет Android Studio, APK, Gradle-проекта, JNI или нативных Android-модулей.
- Нет Godot и Unity.
- Запуск в современном браузере на ПК, ноутбуке и телефоне; на телефоне удобнее альбомная ориентация.
- Локальные ресурсы и офлайн-кэш через service worker; после первого успешного открытия игра может работать без сети.

## Запуск локально

Нужен Node.js 22+ для сборки и проверок.

```bash
npm ci
npm run build
npm start
```

Откройте `http://localhost:8000`. Для простого запуска уже собранной версии можно использовать `python3 -m http.server 8000 --bind 0.0.0.0` и открыть `http://127.0.0.1:8000`.

## Графика и игровой процесс

- WebGL / Three.js renderer, PBR-материалы, освещение и тени.
- Процедурные оригинальные модели техники, пехоты, авиации, зданий и оборонительных сооружений.
- Детализированные городские фасады: утопленные окна, рамы, балконы, входы, крыши, вентиляция и инженерные элементы.
- Снаряжение пехоты: шлемы, очки, бронежилеты, подсумки и рюкзаки.
- Гусеницы танков состоят из отдельных инстансированных траков и анимируются при движении; башни, орудия и специальные модули имеют независимые pivots.
- Башни дополнены парными блоками дымовых гранатомётов и командирской пулемётной установкой с отдельным анимируемым поворотом.
- Повреждения танков визуально разделены на зоны корпуса, башни и гусениц; эффекты появляются по фактическому уровню HP, критические повреждения сопровождаются дымом и вспышками.
- Повреждённые здания постепенно выпускают дым и искры; при уничтожении запускается визуальный обвал с физикой обломков, пылью, огнём и затухающими частицами.
- Уничтожение бронетехники сопровождается локальными вспышками, дымом и разлётом частиц; эффекты ограничены пулами для контроля производительности.
- Ходовая часть танков дополнена инстансированными опорными катками, ступицами и болтами, рычагами подвески, ведущими звёздочками и отдельными грунтозацепами гусениц; вращение синхронизировано со скоростью движения.
- RTS-камера, выбор и управление подразделениями, строительство, экономика, производство и ИИ.
- Сенсорное управление и экономичный графический режим для мобильных браузеров.

Модели создаются из оригинальной процедурной геометрии и лицензированных ресурсов, перечисленных в `assets/*/sources.json` и `licenses/`. Визуальная цель — реалистичная современная RTS, а не точные копии реальной военной техники.

## Проверки

```bash
npm run check
```

GitHub Actions автоматически собирает WebGL bundle, запускает тесты браузерной версии и публикует статический сайт через GitHub Pages.

### Импортированная модель бронетехники

- В репозиторий добавлена оригинальная mid-poly GLB-модель корпуса танка с PBR-материалами брони, стали и изношенных панелей.
- GLB загружается локально через существующий `GLTFLoader`; CDN и сетевые загрузки модели не требуются. Башня, орудие, катки, подвеска и гусеницы остаются отдельными анимируемыми компонентами Three.js.
- После завершения асинхронной загрузки прототипы уже созданной техники пересоздаются. Если GLB не загрузится, остаётся процедурный корпус.
- Воспроизводимый генератор: `tools/generate-mbt-hull.py`; проверка формата GLB, материалов и SHA-256 выполняется в `npm run test:assets`.


### Vehicle subsystem damage

Armored vehicles now receive directional subsystem damage through the normal combat damage pipeline. Hits arriving from the side wear down the track subsystem; frontal/rear hits wear down a turreted vehicle's turret system. Damaged tracks reduce movement speed, and a destroyed track subsystem immobilizes the vehicle. Turret damage increases reload time and degrades aim; a destroyed turret subsystem stops turret weapons from firing or traversing. Repair bays restore hull and subsystem integrity, including recovery from immobilization or a disabled turret. These effects are gameplay state, not renderer-only damage decals.


### Vehicle damage feedback

The selected-vehicle inspector reports hull, tracks, and turret integrity independently, with live condition bars and normal/damaged/failed states. In 3D, track and turret scorch marks follow subsystem integrity rather than total hull HP. A disabled turret displays a blinking red failure beacon and a lowered gun; immobilized vehicles emit a localized track-failure smoke effect. The 2D fallback also marks damaged tracks and disabled turrets, so the feedback remains visible without WebGL.


### WebGL runtime activation

The browser entry now loads the locally bundled Three.js renderer before the game frame loop. The WebGL canvas is layered beneath the transparent input/2D overlay canvas; the existing 2D renderer remains the fallback when WebGL cannot initialize. Desktop starts with the high profile and touch devices select the balanced profile. This activates the existing 3D scene implementation; it does not by itself certify photorealistic asset quality or mobile performance on every device.


### Trying the 3D renderer

The preparation screen exposes the WebGL quality selector, lighting presets, camera-angle slider and a 3D vehicle showroom. Touch devices default to the balanced profile; desktop defaults to high quality. Choose the showroom to enter a sandbox with the available vehicles and structures. If WebGL is unavailable, switch to the classic 2D mode.
