extends RefCounted

const Art = preload("res://art.gd")
const Squad = preload("res://squad.gd")
# --- Таблицы из ~/Game (этап 1; генералы подключены в 7b) ---
# Источники: Game/js/core.js (мир, DIFF, ARMOR_MOD), Game/js/operations.js
# (генералы/форматы/карты). Id доктрин balanced/armor/cyber/air сохранены
# как в Game (doctrine/generalAvailable): armor=Линь (Китай),
# cyber=Волкова (СССР, хакеры), air=Джон Рид (США), balanced=Вектор.
# Поля ability/effect/elite в GAME_GENERALS - совместимость со старым
# интерфейсом навыка (E) и титульного экрана. Прототипы MBT:
# США M1 Abrams, Китай Type 99A, Россия T-90M (только подписи, статы из Game).
const TILE = 64
const COLS = 50
const ROWS = 40
const WORLD_W = 3200
const WORLD_H = 2560
const MAX_UNITS = 70
const START_CREDITS = 6200
const PLAYER_BASE = Vector2(640,1900)
const ENEMY_BASE = Vector2(2540,760)
const NUKE_CD = 90.0
const NUKE_RADIUS = 300.0
const NUKE_DMG = 950.0
const DIFF = {
	"easy":{"name":"ЛЕГКО","income":4,"waveGap":165,"waveSize":4,"buildThink":3.2,"startCredits":6500,"cap":26},
	"normal":{"name":"НОРМА","income":8,"waveGap":125,"waveSize":6,"buildThink":2.6,"startCredits":9000,"cap":40},
	"hard":{"name":"СЛОЖНО","income":15,"waveGap":92,"waveSize":9,"buildThink":2.0,"startCredits":12000,"cap":55}
}
const FORMATS = {
	"1v1":{"name":"1 на 1","player":1,"enemy":1,"desc":"Один боевой отряд у каждой стороны. Быстрый дуэльный старт."},
	"1v2":{"name":"1 на 2","player":1,"enemy":2,"desc":"Вы в меньшинстве: качество против количества."},
	"2v1":{"name":"2 на 1","player":2,"enemy":1,"desc":"Стартовое преимущество в живой силе."},
	"2v2":{"name":"2 на 2","player":2,"enemy":2,"desc":"Классический сбалансированный формат."},
	"3v1":{"name":"3 на 1","player":3,"enemy":1,"desc":"Тройной стартовый отряд против одиночки."},
	"3v2":{"name":"3 на 2","player":3,"enemy":2,"desc":"Небольшой перевес при активном давлении врага."},
	"3v3":{"name":"3 на 3","player":3,"enemy":3,"desc":"Полные стартовые отряды: больше целей и огня."},
	"5v5":{"name":"5 на 5","player":5,"enemy":5,"desc":"Крупная операция: максимум стартовых сил."}
}
const MAPS = {
	"dunes":{"name":"Песчаный рубеж","biome":"desert","seed":20250411,"rocks":46,"resources":1.0,"desc":"Классическая пустыня · сбалансированный фронт"},
	"canyon":{"name":"Красный каньон","biome":"canyon","seed":20261208,"rocks":88,"resources":0.85,"desc":"Красные обрывы · меньше проходов, больше засад"},
	"frontier":{"name":"Зелёная граница","biome":"frontier","seed":48271,"rocks":22,"resources":1.65,"desc":"Оазисы и степь · богатые месторождения, открытый фланг"}
}
const ARMOR_MOD = {
	"bullet":{"inf":1.0,"veh":0.30,"building":0.16},
	"rocket":{"inf":0.42,"veh":1.30,"building":1.05},
	"shell":{"inf":0.55,"veh":1.00,"building":0.95},
	"turret":{"inf":0.62,"veh":0.95,"building":0.80}
}
const GAME_GENERALS = {
	"balanced":{"name":"Вектор","country":"Объединённые силы","role":"Универсальная армия","old_name":"Вектор","desc":"Универсальная армия без штрафов: пехота, танки, авиация и электроника.","signature":"Уникально: «Спектр», перехватчик «Вектор», узел связи, ионная турель","portrait":"command","color":"#66d9ef","ability":"Рывок","effect":"+25% скорости всех отрядов на 10 с","elite":"swift"},
	"armor":{"name":"Линь","country":"Китай","role":"Бронекорпус","old_name":"Бастион","desc":"Наземная техника: +25% прочности. Производство техники на 15% быстрее.","signature":"Уникально: «Колосс», «Таран», бронесклад, бункер «Стена» · прототип MBT — Type 99A","portrait":"lin","color":"#f4bd6a","ability":"Натиск","effect":"Двойной темп огня на 12 с","elite":"guard"},
	"cyber":{"name":"Волкова","country":"СССР","role":"Кибервойна и хакеры","old_name":"Импульс","desc":"Хакеры: +25% дохода и +100 к дальности взлома. Электрооружие: +25% урона.","signature":"Уникально: кибер-коммандос, дрон «Разряд», кибер-узел, ЭМИ-матрица","portrait":"volkova","color":"#b3a0ff","ability":"Ремонт","effect":"Восстановление 5% HP в секунду на 10 с","elite":"repair"},
	"air":{"name":"Джон Рид","country":"США","role":"Авиакрыло и новые технологии","old_name":"Стратос","desc":"Авиация: +20% урона, +15% скорости и +20% прочности.","signature":"Уникально: «Гром», ганшип «Вихрь», аэродром, зенитная батарея · прототип MBT — M1 Abrams","portrait":"reed","color":"#8fe2c0","ability":"Десант","effect":"2 отряда пехоты у выбранного отряда","elite":"raven"}
}
# UNIT_DEFS: Game/js/core.js:93-164 + operations.js:52-111.
# tankClass=true — как в Game (tank/rocket_tank/heavy_tank и наследники tankBase).
# Поле "art" — только существующие ключи art.gd RAW в downloads
# (tank/swift/titan/jet/raven/heli/inf/guard/repair): assets не трогаем,
# типы без своего PNG позже спавнятся существующим спрайтом в том же стиле.
const UNIT_DEFS = {
	"rifle":{"name":"Стрелок","cat":"inf","cost":200,"time":5.0,"hp":130,"speed":60,"radius":9,"range":176,"dmg":12,"rof":0.42,"proj":"bullet","armor":"inf","sight":300,"icon":"rifle","art":"inf","desc":"Автоматчик · эффективен против пехоты"},
	"mg":{"name":"Пулемётчик","cat":"inf","cost":320,"time":6.5,"hp":145,"speed":56,"radius":9,"range":215,"dmg":7,"rof":0.13,"proj":"bullet","armor":"inf","sight":330,"icon":"mg","art":"inf","desc":"Пулемёт · плотный огонь по пехоте"},
	"rpg":{"name":"Гранатомётчик","cat":"inf","cost":350,"time":7.5,"hp":120,"speed":53,"radius":9,"range":245,"dmg":52,"rof":2.4,"proj":"rocket","armor":"inf","sight":330,"splash":38,"icon":"rpg","art":"guard","desc":"РПГ · пробивает технику и строения"},
	"sniper":{"name":"Снайпер","cat":"inf","cost":520,"time":9.0,"hp":105,"speed":49,"radius":9,"range":430,"dmg":95,"rof":3.4,"proj":"bullet","armor":"inf","sight":480,"req":"armory","icon":"sniper","art":"guard","desc":"Дальний точный выстрел · нужен арсенал"},
	"tank":{"name":"Танк «Ястреб»","cat":"veh","cost":800,"time":11.0,"hp":580,"speed":64,"radius":20,"range":285,"dmg":62,"rof":1.7,"proj":"shell","armor":"veh","sight":380,"splash":30,"icon":"tank","art":"tank","turret":true,"barrel":30,"tankClass":true,"desc":"ОБТ · тяжёлая броня и мощная пушка"},
	"scout":{"name":"Разведчик","cat":"veh","cost":520,"time":6.5,"hp":220,"speed":108,"radius":13,"range":210,"dmg":8,"rof":0.2,"proj":"bullet","armor":"veh","sight":470,"icon":"scout","art":"swift","desc":"Быстрый багги · разведка и рейды"},
	"rocket_tank":{"name":"Ракетный танк","cat":"veh","cost":1100,"time":14.0,"hp":520,"speed":54,"radius":20,"range":365,"dmg":85,"rof":3.1,"proj":"rocket","armor":"veh","sight":400,"splash":40,"req":"armory","icon":"rocket_tank","art":"tank","turret":true,"barrel":26,"tankClass":true,"desc":"Ракетный залп · пробивает броню · нужен арсенал"},
	"heavy_tank":{"name":"Тяжёлый танк","cat":"veh","cost":1500,"time":17.0,"hp":1050,"speed":43,"radius":23,"range":300,"dmg":95,"rof":2.2,"proj":"shell","armor":"veh","sight":390,"splash":38,"req":"armory","icon":"heavy_tank","art":"titan","turret":true,"barrel":32,"tankClass":true,"desc":"Толстая броня и тяжёлое орудие · нужен арсенал"},
	"artillery":{"name":"САУ «Молот»","cat":"veh","cost":1300,"time":17.0,"hp":400,"speed":46,"radius":19,"range":540,"dmg":115,"rof":5.6,"proj":"shell","armor":"veh","sight":440,"splash":76,"req":"armory","icon":"artillery","art":"titan","turret":true,"barrel":40,"desc":"Дальний залп по площади · нужен арсенал"},
	"harvester":{"name":"Харвестер","cat":"veh","cost":600,"time":9.0,"hp":340,"speed":56,"radius":19,"armor":"veh","capacity":300,"gatherTime":2.1,"icon":"harvester","art":"repair","harvester":true,"desc":"Сборщик ресурсов · 300 за рейс"},
	"hacker":{"name":"Хакер","cat":"inf","cost":450,"time":7.0,"hp":95,"speed":66,"radius":9,"armor":"inf","sight":360,"icon":"hacker","art":"inf","desc":"Двойной клик — меню: красть деньги или захватить здание"},
	"heli":{"name":"Вертолёт «Оса»","cat":"air","cost":1200,"time":14.0,"hp":380,"speed":126,"radius":17,"range":300,"dmg":45,"rof":1.5,"proj":"rocket","armor":"veh","sight":490,"splash":22,"flying":true,"alt":54,"turret":true,"barrel":16,"req":"armory","icon":"heli","art":"heli","desc":"Боевой вертолёт · ракеты по технике · нужен арсенал"},
	"plane":{"name":"Штурмовик «Клинок»","cat":"air","cost":1700,"time":18.0,"hp":300,"speed":205,"radius":19,"range":360,"dmg":110,"rof":2.8,"proj":"shell","armor":"veh","sight":540,"splash":56,"flying":true,"alt":86,"barrel":22,"req":"armory","icon":"plane","art":"jet","desc":"Реактивный штурмовик · мощный удар по площади · нужен арсенал"},
	"light_tank":{"name":"«Рысь» · лёгкий танк","cat":"veh","cost":580,"time":8.0,"hp":350,"speed":94,"radius":17,"range":240,"dmg":38,"rof":1.25,"proj":"shell","armor":"veh","sight":380,"splash":30,"icon":"tank","art":"swift","turret":true,"barrel":30,"tankClass":true,"silhouette":"light","desc":"Быстрые фланговые атаки · лёгкая броня"},
	"siege_tank":{"name":"«Копьё» · осадный танк","cat":"veh","cost":1050,"time":14.0,"hp":460,"speed":45,"radius":20,"range":410,"dmg":90,"rof":3.4,"proj":"shell","armor":"veh","sight":380,"splash":30,"icon":"tank","art":"tank","turret":true,"barrel":42,"tankClass":true,"silhouette":"siege","desc":"Дальняя пушка · уязвим в ближнем бою"},
	"aa_tank":{"name":"«Страж» · зенитный танк","cat":"veh","cost":850,"time":11.0,"hp":500,"speed":69,"radius":20,"range":350,"dmg":18,"rof":0.28,"proj":"bullet","armor":"veh","sight":380,"splash":0,"antiAir":true,"icon":"tank","art":"tank","turret":true,"barrel":30,"tankClass":true,"silhouette":"aa","desc":"Скорострельная спарка · приоритет авиации"},
	"flame_tank":{"name":"«Вулкан» · штурмовой танк","cat":"veh","cost":950,"time":13.0,"hp":800,"speed":49,"radius":20,"range":175,"dmg":42,"rof":0.8,"proj":"flame","armor":"veh","sight":380,"splash":68,"icon":"tank","art":"tank","turret":true,"barrel":30,"tankClass":true,"silhouette":"flame","desc":"Ближний бой · термобарический урон по площади"},
	"rail_tank":{"name":"«Горизонт» · рельсотрон","cat":"veh","cost":2100,"time":22.0,"hp":780,"speed":51,"radius":20,"range":470,"dmg":160,"rof":3.8,"proj":"rail","armor":"veh","sight":380,"splash":30,"req":"armory","tech":"weapons","icon":"tank","art":"tank","turret":true,"barrel":46,"tankClass":true,"silhouette":"rail","desc":"Прототип · арсенал + исследование «Умные боеприпасы»"},
	"shock_tank":{"name":"«Разряд» · ЭМИ-танк","cat":"veh","cost":1750,"time":19.0,"hp":680,"speed":57,"radius":20,"range":290,"dmg":62,"rof":2.8,"proj":"shell","armor":"veh","sight":380,"splash":30,"shock":1.3,"req":"armory","icon":"tank","art":"tank","turret":true,"barrel":30,"tankClass":true,"silhouette":"shock","desc":"Электрическая дуга · оглушение цели на 1,3 с"},
	"specter":{"name":"«Спектр» · разведчик-снайпер","cat":"inf","cost":620,"time":9.5,"hp":115,"speed":58,"radius":9,"range":445,"dmg":82,"rof":2.9,"proj":"bullet","armor":"inf","sight":520,"req":"armory","icon":"sniper","art":"guard","general":"balanced","desc":"Малозаметный стрелок · точный огонь на предельной дистанции"},
	"vector_jet":{"name":"«Вектор» · перехватчик","cat":"air","cost":1550,"time":16.0,"hp":320,"speed":235,"radius":18,"range":340,"dmg":72,"rof":1.5,"proj":"rocket","armor":"veh","sight":560,"splash":24,"flying":true,"alt":92,"barrel":18,"req":"armory","icon":"plane","art":"jet","general":"balanced","desc":"Быстрый перехватчик · ракеты по воздуху и технике"},
	"juggernaut":{"name":"«Колосс» · супертяжёлый танк","cat":"veh","cost":2200,"time":24.0,"hp":1750,"speed":37,"radius":26,"range":330,"dmg":130,"rof":2.6,"proj":"shell","armor":"veh","sight":380,"splash":30,"barrel":36,"req":"armory","icon":"heavy_tank","art":"titan","turret":true,"tankClass":true,"silhouette":"rail","general":"armor","desc":"Подвижная крепость · выдерживает массированный огонь"},
	"ram_tank":{"name":"«Таран» · штурмовой танк","cat":"veh","cost":1400,"time":16.0,"hp":1150,"speed":76,"radius":21,"range":205,"dmg":78,"rof":1.1,"proj":"shell","armor":"veh","sight":380,"splash":30,"barrel":30,"req":"armory","icon":"tank","art":"titan","turret":true,"tankClass":true,"silhouette":"flame","general":"armor","desc":"Скоростной прорыв · сокрушает оборону в упор"},
	"cyber_commando":{"name":"Кибер-коммандос","cat":"inf","cost":780,"time":11.0,"hp":170,"speed":67,"radius":9,"range":230,"dmg":34,"rof":0.35,"proj":"bullet","armor":"inf","sight":400,"shock":0.5,"req":"armory","icon":"rpg","art":"guard","general":"cyber","desc":"ЭМИ-винтовка · пробивает броню и оглушает цель"},
	"emp_drone":{"name":"Дрон «Разряд»","cat":"air","cost":1150,"time":13.0,"hp":260,"speed":168,"radius":15,"range":280,"dmg":44,"rof":2.2,"proj":"rocket","armor":"veh","sight":520,"splash":20,"shock":1.1,"flying":true,"alt":62,"turret":true,"barrel":14,"req":"armory","icon":"heli","art":"raven","general":"cyber","desc":"Беспилотник · электрический залп с воздуха"},
	"stratos_bomber":{"name":"Бомбардировщик «Гром»","cat":"air","cost":2300,"time":24.0,"hp":420,"speed":170,"radius":24,"range":400,"dmg":190,"rof":4.2,"proj":"shell","armor":"veh","sight":520,"splash":108,"flying":true,"alt":110,"barrel":24,"req":"armory","icon":"plane","art":"jet","general":"air","desc":"Стратегический бомбардировщик · ковровый удар по площади"},
	"stratos_gunship":{"name":"Ганшип «Вихрь»","cat":"air","cost":1450,"time":16.0,"hp":520,"speed":138,"radius":19,"range":330,"dmg":58,"rof":0.75,"proj":"bullet","armor":"veh","sight":520,"splash":0,"flying":true,"alt":70,"turret":true,"barrel":20,"req":"armory","icon":"heli","art":"heli","general":"air","desc":"Тяжёлый ганшип · непрерывный огонь по земле и воздуху"}
}
# BUILD_DEFS: Game/js/core.js:166-222 + operations.js:112-162.
# Продажа здания: floor(cost*0.5) (entities.js spawnBuilding sellValue).
const BUILD_DEFS = {
	"command":{"name":"Командный центр","cost":0,"time":0.0,"hp":2600,"size":4,"power":-2,"icon":"command","cat":"struct","dropoff":true,"art":"command","desc":"Сердце базы. Принимает ресурсы."},
	"power":{"name":"Электростанция","cost":400,"time":7.0,"hp":900,"size":3,"power":10,"icon":"power","cat":"struct","art":"plant","desc":"Даёт +10 энергии для производства"},
	"barracks":{"name":"Казармы","cost":700,"time":8.0,"hp":1150,"size":3,"power":-2,"icon":"barracks","cat":"struct","produces":"inf","art":"arsenal","desc":"Готовит стрелков, пулемётчиков, гранатомётчиков и снайперов"},
	"factory":{"name":"Военный завод","cost":1200,"time":11.0,"hp":1500,"size":4,"power":-3,"icon":"factory","cat":"struct","produces":"veh","art":"plant","desc":"Выпускает танки, разведчиков, САУ и харвестеры"},
	"supply":{"name":"Центр снабжения","cost":900,"time":9.0,"hp":1250,"size":3,"power":-2,"icon":"supply","cat":"struct","dropoff":true,"art":"plant","desc":"Принимает ресурсы от харвестеров"},
	"turret":{"name":"Турель","cost":550,"time":8.0,"hp":780,"size":2,"power":-2,"icon":"turret","cat":"struct","weapon":{"range":310,"dmg":38,"rof":2.0,"proj":"shell","splash":24},"art":"tower","desc":"Автоматическое орудие против танков и пехоты"},
	"gun_tower":{"name":"Пулемётная вышка","cost":450,"time":6.0,"hp":700,"size":2,"power":-1,"icon":"gun_tower","cat":"struct","weapon":{"range":295,"dmg":7,"rof":0.14,"proj":"bullet"},"art":"tower","desc":"Дёшево · косит пехоту"},
	"rocket_tower":{"name":"Ракетная башня","cost":850,"time":10.0,"hp":880,"size":2,"power":-3,"icon":"rocket_tower","cat":"struct","weapon":{"range":395,"dmg":78,"rof":3.0,"proj":"rocket","splash":34},"art":"comet","desc":"Дальняя оборона · против техники"},
	"armory":{"name":"Арсенал","cost":1000,"time":10.0,"hp":1300,"size":3,"power":-3,"icon":"armory","cat":"struct","produces":"air","art":"arsenal","desc":"Открывает продвинутую технику, вертолёты и самолёты"},
	"nuke":{"name":"Ядерная шахта","cost":2000,"time":22.0,"hp":1600,"size":3,"power":-6,"icon":"nuke","cat":"struct","nuke":true,"art":"comet","desc":"Готовит ядерный удар по выбранной точке · перезарядка 90 с"},
	"repair":{"name":"Ремонтный цех","cost":800,"time":9.0,"hp":1150,"size":3,"power":-2,"icon":"repair","cat":"struct","repair":true,"art":"plant","desc":"Ремонтирует технику в радиусе действия"},
	"relay":{"name":"Узел связи","cost":520,"time":8.0,"hp":900,"size":2,"power":8,"icon":"power","cat":"struct","art":"relay","general":"balanced","desc":"Резервная энергия и координация штаба · доктрина «Вектор»"},
	"airbase":{"name":"Аэродром","cost":1250,"time":12.0,"hp":1500,"size":4,"power":-3,"icon":"plane","cat":"struct","produces":"air","art":"arsenal","general":"air","desc":"Передовой аэродром · выпускает авиацию · доктрина «Стратос»"},
	"bunker":{"name":"Бункер «Стена»","cost":900,"time":10.0,"hp":1400,"size":2,"power":-2,"icon":"turret","cat":"struct","weapon":{"range":315,"dmg":44,"rof":1.6,"proj":"shell","splash":20},"art":"tower","general":"armor","desc":"Усиленное орудие · переживает артиллерийский обстрел · доктрина «Бастион»"},
	"emp_array":{"name":"ЭМИ-матрица","cost":1150,"time":12.0,"hp":980,"size":2,"power":-4,"icon":"turret","cat":"struct","weapon":{"range":345,"dmg":52,"rof":2.4,"proj":"shell","shock":1.6},"art":"comet","general":"cyber","desc":"Электрический шторм · оглушает группы техники · доктрина «Импульс»"},
	"ion_turret":{"name":"Ионная турель","cost":1000,"time":11.0,"hp":920,"size":2,"power":-3,"icon":"turret","cat":"struct","weapon":{"range":360,"dmg":60,"rof":2.7,"proj":"rail"},"art":"tower","general":"balanced","desc":"Ионный луч · точный удар по технике · доктрина «Вектор»"},
	"aa_battery":{"name":"Зенитная батарея","cost":950,"time":10.0,"hp":900,"size":2,"power":-3,"icon":"turret","cat":"struct","weapon":{"range":420,"dmg":75,"rof":1.8,"proj":"rocket","splash":26},"art":"tower","general":"air","desc":"Дальний зенитный залп · прикрывает аэродром · доктрина «Стратос»"},
	"armor_depot":{"name":"Бронесклад","cost":850,"time":9.0,"hp":1250,"size":3,"power":-2,"icon":"repair","cat":"struct","repair":true,"art":"plant","general":"armor","desc":"Полевой ремонт бронетехники · доктрина «Бастион»"},
	"cyber_hub":{"name":"Кибер-узел","cost":700,"time":8.0,"hp":950,"size":2,"power":12,"icon":"power","cat":"struct","art":"arsenal","general":"cyber","desc":"Квантовый генератор энергии · доктрина «Импульс»"},
	"shock_tower":{"name":"Башня «Тесла»","cost":1050,"time":12.0,"hp":950,"size":2,"power":-4,"icon":"turret","cat":"struct","weapon":{"range":330,"dmg":58,"rof":2.6,"proj":"shell","shock":1.5},"art":"tower","desc":"Электрический разряд · урон и остановка врага на 1,5 с"}
}
# TECHS / ростеры: Game/js/operations.js:163-189, 333-347; кучи: terrain.js:6-14.
const TECHS = {
	"armor":{"name":"Композитная броня","desc":"+20% прочности всех юнитов","cost":700,"time":18.0,"icon":"heavy_tank"},
	"weapons":{"name":"Умные боеприпасы","desc":"+15% урона · открывает рельсотрон","cost":850,"time":22.0,"icon":"rpg"},
	"engines":{"name":"Гибридные двигатели","desc":"+15% скорости всех юнитов","cost":600,"time":16.0,"icon":"scout"},
	"optics":{"name":"Спутниковая оптика","desc":"+25% обзора всех юнитов","cost":500,"time":15.0,"icon":"sniper"},
	"logistics":{"name":"Роботизированный конвейер","desc":"+20% скорости производства и стройки","cost":800,"time":20.0,"icon":"factory"},
	"mining":{"name":"Умная добыча","desc":"+50% вместимости харвестеров","cost":600,"time":16.0,"icon":"harvester"},
	"nanites":{"name":"Ремонтные наниты","desc":"Все юниты восстанавливают 1% HP в секунду вне боя","cost":1000,"time":26.0,"icon":"repair"},
	"networks":{"name":"Квантовая сеть","desc":"+25% дохода всех хакеров","cost":900,"time":24.0,"icon":"hacker"},
	"network_war":{"name":"Сетецентрическая война","desc":"+20% обзора и +10% урона всех юнитов","cost":950,"time":25.0,"icon":"sniper","general":"balanced"},
	"composite_fort":{"name":"Композитные укрепления","desc":"+25% прочности строений и +10% прочности техники","cost":1000,"time":27.0,"icon":"heavy_tank","general":"armor"},
	"quantum_net":{"name":"Квантовый разум","desc":"+50% дохода хакеров и +20% урона электрооружия","cost":950,"time":25.0,"icon":"hacker","general":"cyber"},
	"air_supremacy":{"name":"Авиапревосходство","desc":"Авиация: +25% урона, +15% скорости, +20% прочности","cost":1000,"time":26.0,"icon":"plane","general":"air"}
}
const GENERAL_TECH = {"balanced":"network_war","armor":"composite_fort","cyber":"quantum_net","air":"air_supremacy"}
const START_ROSTERS = {
	"player":["rifle","mg","rpg","sniper","light_tank"],
	"enemy":["rifle","rpg","mg","tank","scout"]
}
const START_POINT_PLAYER = Vector2(800,2110)
const START_POINT_ENEMY = Vector2(2050,980)
const PILE_SPOTS = [
	Vector2(1310,2030),Vector2(1300,1450),Vector2(1600,1660),Vector2(1520,1020),
	Vector2(1770,760),Vector2(2010,1600),Vector2(2420,2010)
]
const PILE_AMOUNTS = [6500,6000,8000,7000,6500,5500,4500]
const BUILD_TABS = {
	"struct":["power","barracks","factory","supply","armory","nuke","repair","relay","airbase","armor_depot","cyber_hub"],
	"def":["turret","gun_tower","rocket_tower","shock_tower","bunker","emp_array","ion_turret","aa_battery"],
	"inf":["rifle","mg","rpg","sniper","hacker","specter","cyber_commando"],
	"veh":["tank","light_tank","siege_tank","aa_tank","flame_tank","scout","harvester","rocket_tank","artillery","heavy_tank","shock_tank","rail_tank","juggernaut","ram_tank"],
	"air":["heli","plane","vector_jet","emp_drone","stratos_bomber","stratos_gunship"]
}
const BUILDINGS = ["power","barracks","plant","arsenal","nuke","tower","comet"]
const ADVANCED = ["swift","titan","jet","raven","guard","repair"]
const SITES = [Vector2(540,632),Vector2(953,1005),Vector2(777,537),Vector2(367,704),Vector2(190,763),Vector2(839,1289),Vector2(1240,580),Vector2(1292,1074),Vector2(1625,574),Vector2(1767,818),Vector2(1188,264)]
const SPEEDS = [1.0,1.5,2.0]
const SPEED_LABELS = ["x1","x1,5","x2"]
const COMET_RADIUS = 224.0
const FLIGHT = 1.92
# Порядок карточек на титульном экране (совпадает со старыми choose_0..2 + новый 4-й).
const DOCTRINE_ORDER = ["air","armor","cyber","balanced"]
var game
var general: String = "air"
var profile: Dictionary = {}
var speed_index: int = 1
var advanced: bool = false
var arsenal: Squad
var silo: Squad
var skill_wait: float = 0.0
var buff: float = 0.0
var speed_buff: float = 0.0
var rocket_wait: float = 0.0
var rocket_time: float = 0.0
var wave: float = 0.0
var rocket_at: Vector2
var rocket_from: Vector2
var missile: Sprite2D
var next_smoke: float = 0.0
var suggested: Array[Vector2] = []

func _init() -> void:
	profile = GAME_GENERALS["air"]

func reset() -> void:
	Engine.time_scale = 1.0
	advanced = false
	arsenal = null
	silo = null
	missile = null
	suggested.clear()
	skill_wait = 0
	buff = 0
	speed_buff = 0
	rocket_wait = 0
	rocket_time = 0
	wave = 0

func choose(index: int) -> void:
	choose_doctrine(DOCTRINE_ORDER[clampi(index,0,DOCTRINE_ORDER.size()-1)])

func choose_doctrine(id: String) -> void:
	if not GAME_GENERALS.has(id): return
	general = id
	profile = GAME_GENERALS[id]

func price(kind: String) -> int:
	return int(game.PRICE[kind])

func available(building: Squad) -> bool:
	return is_instance_valid(building) and building.hp>0 and building.build_left<=0

func spawn_point() -> Vector2:
	var dest: Vector2 = game.selection_center()
	var exit: Vector2 = arsenal.position+Art.heading(dest-arsenal.position)*156.0
	return game.nav.get_point_position(game._free_cell(exit))

func suggest(kind: String) -> void:
	# Плюсики-подсказки на предустановленных SITES убраны: здание можно
	# ставить на любом свободном месте поля (проверка - can_build в main).
	suggested.clear()

func snap(p: Vector2) -> Vector2:
	for site in suggested:
		if p.distance_to(site)<37.0/game.cam.zoom.x: return site
	return p

func built(u: Squad) -> void:
	if u == arsenal:
		game._message("Арсенал готов: новые танки, самолёт и особый отряд.",Art.ICE,5)
		if game.mode=="":
			game.building = false
			advanced = true
		game.ui.reinforcements()
	if u == silo:
		game._message("Ракетная башня готова. Выберите «Ракета» или нажмите R.",Art.GOLD,5)

func lost(u: Squad) -> void:
	# Очереди теперь на зданиях: разрушенное здание возвращает свои заказы.
	for kind in u.prod_queue: game.credits += price(kind)
	u.prod_queue.clear()
	if u==arsenal:
		arsenal = null
		advanced = false
		game.ui.reinforcements()
		game._message("Арсенал разрушен. Особые заказы возвращены.",Art.RED,4)
	elif u==silo:
		silo = null
		if game.mode=="rocket":
			game.mode=""
			game.hint_time=0
		game._message("Ракетная башня разрушена",Art.RED,4)

func use_skill() -> void:
	if skill_wait>0:
		game._banner("%s: ещё %d с" % [profile.ability,ceili(skill_wait)],Art.GOLD,2)
		return
	match general:
		"air":
			if game.pop+game._queued_count()+2>game.MAX_POP:
				game._banner("Для десанта нужны два свободных места",Art.GOLD)
				return
			var at: Vector2 = game.selection_center()
			for i in [-1,1]:
				var p: Vector2 = game.nav.get_point_position(game._free_cell(at+Vector2(69*i,65)))
				var recruit: Squad = game._spawn("inf",0,p)
				recruit.i_time=2.3
				game._add(recruit)
				game.fx.dust(p,1.45)
				game.fx.floating(p,"+ Десант",Art.ICE)
			game._recount()
			game._banner("Десант прибыл к выбранному отряду",Art.ICE,3.0)
		"armor":
			buff=12
			game._banner("Натиск: двойной темп огня на 12 секунд",Art.GOLD,3.0)
		"cyber":
			buff=10
			game._banner("Ремонт: отряды и строения восстанавливаются 10 секунд",Art.ICE,3.0)
		"balanced":
			speed_buff=10
			game._banner("Рывок: +25% скорости всех отрядов на 10 секунд",Art.ICE,3.0)
	for u in game.units:
		if u.side==0 and u.mobile and game._visible(u.position):
			game.fx.glow(u.aim(),83,Color(Art.GOLD if general=="armor" else Art.ICE,0.55),0.5)
	skill_wait=42
	game.sound("gain",1.3,-9)

func service() -> void:
	var mechanics: Array = []
	for u in game.units:
		if u.kind=="repair": mechanics.append(u)
	for u in game.units:
		if u.side!=0 or u.build_left>0 or u.hp>=u.maximum: continue
		var gain: float = u.maximum*0.05 if general=="cyber" and buff>0 else 0.0
		if u.mobile and Art.dist(u.position,game.HOME)<260: gain+=7.0
		for truck in mechanics:
			if truck!=u and Art.dist(u.position,truck.position)<224:
				gain+=21.0
				break
		if gain>0:
			u.hp = minf(u.maximum,u.hp+gain)
			u.healing = 0.88

func aim_rocket() -> void:
	if not available(silo):
		game._banner("Сначала постройте ракетную башню",Art.GOLD)
	elif rocket_wait>0:
		game._banner("Ракета будет готова через %d с" % ceili(rocket_wait),Art.GOLD)
	elif game.mode=="rocket": game.mode=""
	else:
		game.mode="rocket"
		game._banner("Ракетная башня: выберите цель на карте",Art.GOLD,45)

func launch(at: Vector2) -> void:
	game.mode=""
	if not available(silo) or rocket_wait>0: return
	rocket_at = at
	rocket_from = silo.position-Vector2(0,115)
	rocket_wait=50
	rocket_time=FLIGHT
	next_smoke=0
	missile=Art.sprite(game.fx,"spark",rocket_from,15,9)
	missile.scale.y *= 1.7
	missile.material=Art.add
	var plume: Sprite2D=Art.sprite(missile,"light",Vector2(0,12),46,0)
	plume.scale=Vector2(0.13,0.29)
	plume.modulate=Color(1.0,0.46,0.06,0.94)
	plume.material=Art.add
	game.fx.glow(rocket_from,119,Art.GOLD,0.7,6)
	game.sound("switch",0.46,-6)
	game._banner("Ракета в полёте",Art.GOLD,1.55)

func update(dt: float) -> void:
	skill_wait=maxf(0.0,skill_wait-dt)
	buff=maxf(0.0,buff-dt)
	speed_buff=maxf(0.0,speed_buff-dt)
	rocket_wait=maxf(0.0,rocket_wait-dt)
	wave=maxf(0.0,wave-dt)
	if rocket_time<=0: return
	rocket_time=maxf(0.0,rocket_time-dt)
	var t: float = 1.0-rocket_time/FLIGHT
	var v: Vector2 = rocket_from.lerp(rocket_at,smoothstep(0.0,1.0,t))-Vector2(0,sin(t*PI)*405.0)
	missile.rotation=missile.position.angle_to_point(v)+PI/2
	missile.position=v
	next_smoke-=dt
	if next_smoke<=0 and game._visible(v):
		next_smoke=0.068
		game.fx.cloud(v,41,Vector2(6,-17),Color(1.85,1.51,1.10,0.82),0.89,7)
	if rocket_time>0: return
	missile.queue_free()
	wave=0.76
	game.fx.blast(rocket_at,205,true)
	game.fx.glow(rocket_at,580,Color(1,0.77,0.35,0.82),0.51,8)
	for i in range(5):
		var edge: Vector2 = rocket_at+Vector2.from_angle(TAU*i/5)*Vector2(148,91)
		game.fx.dust(edge,2.0)
		game.fx.scar(edge,87)
	game.sound("fall",0.34,-3)
	game.sound("boom",0.27,-3)
	for enemy in game.units.duplicate():
		if enemy.side==1 and Art.dist(rocket_at,enemy.aim())<=COMET_RADIUS+enemy.radius*0.45:
			game._damage(enemy,880.0,"rocket")
	if game._visible(rocket_at) and game.shake_guard<=0: Juice.shake(game.cam,7.6,0.22)
