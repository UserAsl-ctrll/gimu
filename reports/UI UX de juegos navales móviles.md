# GIMU tiene que enseñar, no contar

Los grandes dejan el mapa libre, responden a cada toque al momento y enseñan el estado con dibujos en vez de frases. GIMU hace lo contrario: casi todo lo que cuenta lo cuenta con texto dentro de cajas azules, no tiene ni un solo sonido y un ascenso pasa como una línea más entre los avisos. La decisión es **copiar cinco cosas concretas: las órdenes de Call of Dragons y Rise of Kingdoms, la jerarquía de botones de Clash of Clans y Clash Royale, los códigos de color y forma de Sea Power, los avisos de impacto de World of Warships y el arranque jugado de Plants vs. Zombies**. La base de GIMU ya es la correcta: un solo mapa, batallas en el sitio, arrastrar para ordenar y reloj que afloja en combate. No hay que rehacer el juego. Hay que rehacer lo que se ve y se toca, en el orden de la tabla siguiente.

**De dónde sale esto.** La investigación se hizo con extractos de buscador. Casi ninguna página se pudo abrir entera (solo algunas guías oficiales y código publicado), y **nadie ha visto capturas ni vídeos de estos juegos**. Se sabe qué hacen y dónde colocan las cosas, pero no sus medidas, colores ni tiempos exactos. Muchas fuentes son wikis de aficionados, guías y opiniones de foro. Para leer el informe basta una regla: **lo que lleva enlace es un dato publicado; lo que va como «Propuesta» es decisión mía, y sus números hay que probarlos en un móvil**. Lo que digo de GIMU «hoy» lo he leído en su código.

## Diez cosas que copiar, en este orden

| # | Qué se hace en GIMU | De quién se copia | Cómo está hoy |
|---|---|---|---|
| 1 | Botones y paneles con borde, volumen e icono propio. Un único botón dorado: «lo que toca ahora» | [Clash Royale](https://www.therookies.co/blog/education/game-design-ux-best-practices-detailed-breakdown-of-clash-royale): amarillo solo para la acción clave | Cajas planas casi del color del mar e iconos genéricos de Google |
| 2 | Mapa libre: una franja arriba, grupos a la derecha, órdenes abajo | [Clash of Clans](https://supercell.com/en/games/clashofclans/blog/news/weve-revamped-the-clash-of-clans-user-interface/) y [Call of Dragons](https://cod.guide/legions/) | Cinco datos con letrero, hasta tres avisos de texto y una columna de botones arriba a la derecha |
| 3 | Mandar con un gesto: arrastrar la tarjeta del grupo al mapa, con línea, destino y tiempo | [Call of Dragons](https://cod.guide/legions/) y [Rise of Kingdoms](https://riseofkingdomsguides.com/updates/) | Se arrastra desde el barco, pero no desde la tarjeta. Tocar el mar pide confirmar |
| 4 | Impactos que se ven y se oyen: destello, número, barra que cae, insignia, sonido | [World of Warships](https://worldofwarships.com/en/news/game-guides/ui-w-ui/) y [Call of Dragons](https://callofdragonsguides.com/version-1-0-17-roots-of-war/) | Hay humo, fuego y sacudida. No hay números ni sonido |
| 5 | Amigo azul y redondo, enemigo rojo y en rombo, desconocido amarillo con «?» | [Sea Power](https://tvtropes.org/pmwiki/pmwiki.php/VideoGame/SeaPowerNavalCombatInTheMissileAge) | Azul grisáceo contra rojo apagado |
| 6 | Un solo encargo activo en pantalla, con distancia y botón «Ir» | [Genshin Impact](https://genshin-impact.fandom.com/wiki/Quest/Menu) | Lista de textos dentro de un panel |
| 7 | Tocar un enemigo abre una tarjeta: silueta, fuerza, resultado previsto y tres botones | [Black Flag Resynced](https://www.theclick.gg/black-flag-resynced-ship-combat-boarding/) y [Pirates!](https://sidmeierspirates.fandom.com/wiki/City) | Ficha de filas, con «sois más fuertes» en letra |
| 8 | Primeros minutos jugados, con ocho palabras como máximo por instrucción | [Plants vs. Zombies](https://notes.hamatti.org/sources/talks/how-i-got-my-mom-to-play-through-plants-vs.-zombies) | Cinco textos seguidos al empezar, que se pueden saltar |
| 9 | Fichas con el barco o el capitán en grande, y subir de nivel eligiendo entre dos cartas | [XCOM 2](https://strategywiki.org/wiki/XCOM_2/Ranger) | Ya se elige entre dos mejoras, pero son botones de texto en una ficha larga y sin retratos |
| 10 | Celebrar de verdad: ascenso a pantalla completa, lo pequeño sin interrumpir | Propuesta propia; no hay fuente que dé la receta | Una línea de aviso |

Las cuatro primeras cambian lo que se nota en cada segundo de partida, así que van antes que cualquier contenido nuevo.

## La pantalla se vacía y solo queda un botón que manda

**Lo que hacen los grandes.** Supercell rehízo la interfaz de Clash of Clans en octubre de 2026 y dejó las dos mitades del juego en las esquinas de abajo: **Batalla a la izquierda, Construir a la derecha, con el mismo peso** ([Supercell](https://supercell.com/en/games/clashofclans/blog/news/weve-revamped-the-clash-of-clans-user-interface/)). Sus menús se abren como paneles sobre la aldea, sin sustituirla ([typenorm](https://typenorm.com/apps/clash-of-clans)). En Clash Royale el amarillo marca la acción clave, el verde las secundarias y el rojo queda para las notificaciones, según un análisis que ya tiene años ([Górnicki](https://gornicki.me/journal/ux-in-clash-royale-part-1/)). Polytopia presume de dejar jugar un juego de estrategia serio en vertical con un solo pulgar ([Rewinder](https://www.rewinder.co.uk/how-the-battle-of-polytopia-approaches-mobile-vs-pc-switch/)). En el mar, World of Warships coloca así el mando: marcador arriba en el centro, estado de tu barco abajo a la izquierda y armas abajo en el centro ([wiki de WoWS](https://world-of-warships.fandom.com/wiki/Battle_HUD)).

**Por qué GIMU parece de aficionado, con números.** El fondo de los paneles contra el mar tiene un contraste de **1,25 a 1**, cuando la norma pide 3 a 1 para el borde de un control ([resumen de WCAG 2.2](https://dev.to/sebitlab/wcag-22-aa-color-contrast-focus-2411-2413-target-size-258-copy-paste-css-react-1p79)). Por eso parecen rectángulos pegados encima. El rojo de peligro se queda en 3,2 a 1 sobre el panel, y Apple pide 4,5 para texto normal ([Apple](https://developer.apple.com/design/human-interface-guidelines/accessibility)). Algunos botones miden 38 puntos de alto, por debajo de los 44 de Apple ([controles de juego](https://developer.apple.com/design/human-interface-guidelines/game-controls)) y de los 48 de Google ([Material](https://m2.material.io/design/layout/applying-density.html#usage)). Además, «Contestar», la única acción urgente, está arriba a la derecha, donde el pulgar llega mal.

**Propuesta: así queda la pantalla vertical**, que es la que se diseña primero. La horizontal usa las mismas piezas.

| Zona | Qué hay | Regla |
|---|---|---|
| Arriba, una franja fina | Rango, suministros y víveres, cada uno con icono. Ministerio y Pueblo pasan a la ficha de mando | Tres números como máximo |
| Debajo, a la izquierda | El encargo activo: icono, frase de ocho palabras, distancia e «Ir» | Uno solo; tocarlo traza la ruta |
| Borde derecho | Tarjetas de grupo: silueta, vida y un icono de lo que hacen | Tocar elige; tocar otra vez lleva la cámara; arrastrar ordena |
| Izquierda, parte baja | Pausa y velocidad | Siempre a mano |
| Esquinas de abajo | «Encargos» y «Flota», grandes. Entre ambos, «Carta» para alejar el mapa | Dejan sitio a la tarjeta cuando se elige algo |
| Abajo, al elegir algo | Tarjeta con cuatro órdenes como máximo. Lo urgente, en dorado, justo encima | Nunca tapa más de un tercio |

El acabado de los paneles es siempre el mismo: borde claro visible, luz en el canto de arriba, sombra debajo y esquinas cortadas. El botón se hunde al pulsarlo. Los iconos se dibujan para GIMU en una sola familia. Cada aviso pasa de párrafo a icono y una línea, y se ve uno a la vez, con el resto guardado en un historial. La identidad se copia de Highfleet, cuyo creador describe su interfaz como un pequeño museo donde se puede tocar todo ([Game Developer](https://www.gamedeveloper.com/design/designing-i-highfleet-i-a-strategy-game-with-heavy-machinery-and-twirling-knobs)). También se le critica por recargado y difícil de leer ([Cultured Vultures](https://culturedvultures.com/highfleet-review/)), así que la copia se limita a tres detalles: el barrido de radar, el panel de radio y el sello de los ascensos.

## Mandar es arrastrar, y la cámara no se mueve sola

**Lo que hacen los grandes.** En Call of Dragons se manda de dos maneras: manteniendo y arrastrando la tropa en el mapa, o **arrastrando el retrato de su héroe desde la lista del lado derecho**. Si el destino es imposible, la tropa va al punto accesible más cercano en vez de rechazar la orden ([cod.guide](https://cod.guide/legions/)). Rise of Kingdoms añadió líneas que muestran el objetivo de cada tropa y un modo rápido en el que tocar terreno mueve y tocar un enemigo ataca ([registro de cambios](https://riseofkingdomsguides.com/updates/)). También vuelve translúcido lo que arrastras, para que el dedo no tape el destino ([versión 1.0.82](https://riseofkingdomsguides.com/rise-of-kingdoms-1-0-82-dragon-boat-bash-update/)). Rome: Total War en móvil **frena el juego solo mientras das una orden compleja, y viene activado de serie** ([Feral](https://www.feralinteractive.com/en/games/rometw/android-ios/imperium-update/)). Bad North baja a una quinta parte de la velocidad mientras eliges destino, según una reseña ([Hardcore Droid](https://www.hardcoredroid.com/bad-north-jotunn-edition-review/)).

**Propuesta para las órdenes.** Se podrá arrastrar igual desde el barco que desde su tarjeta. Mientras el dedo se mueve, el mundo va a un cuarto de velocidad, el grupo se ve translúcido y una línea llega hasta una marca dibujada por encima del dedo, con la hora de llegada. La marca cambia según lo que haya debajo: ir, atacar, escoltar o amarrar. Tocar el mar da la orden directamente, porque corregirla es inmediato; mantener pulsado será patrullar, y esa orden seguirá también en la tarjeta. Tocar un enemigo abre antes su tarjeta, porque atacar sí cuesta. Toda orden contesta en menos de una décima de segundo con un anillo, un sonido corto y un «recibido», aunque el barco tarde en virar. Las tarjetas necesitan algo de margen con el borde derecho, porque en Android ese borde también es el gesto de «atrás».

**La cámara es del jugador.** GIMU ya lo cumple y no debe perderlo: los jugadores de Sea Power se quejaron de que la cámara saltaba sola a cada misil lanzado ([Steam](https://steamcommunity.com/app/1286220/discussions/0/805719227954760582/)). La salida es ofrecer el viaje. Una flecha en el borde o un botón «Ver ataque» lleva allí con un toque. Para el zoom, el modelo es Rise of Kingdoms, que dedicó **90 días** a que dos dedos fueran de la ciudad al mundo sin carga ni cortes ([Lilith](http://forum.lilithgame.com/viewtopic.php?t=20680)), y que de lejos cambia los soldados por rombos y retratos ([versión 1.0.82](https://riseofkingdomsguides.com/rise-of-kingdoms-1-0-82-dragon-boat-bash-update/)). GIMU ya tiene niveles de zoom, pero sus barcos se ven pequeños: de lejos, uno de 150 metros se dibuja a unos 24 puntos. Propongo que nunca baje de 32 y que la partida arranque más cerca. En vertical no pondría minimapa fijo, porque se come el mapa; el botón «Carta» hace ese trabajo.

## El combate se tiene que ver, oír y entender de un vistazo

**Quién es quién.** Sea Power usa círculo para amigo, rombo para enemigo y cuadrado para desconocido, con azul, rojo y amarillo ([TV Tropes](https://tvtropes.org/pmwiki/pmwiki.php/VideoGame/SeaPowerNavalCombatInTheMissileAge)); Command: Modern Operations emplea los mismos tres colores ([manual](https://ftp.matrixgames.com/pub/CommandModernOperations/CMO%20manual%20EBOOK.pdf)). Rise of Kingdoms pinta lo propio de verde y lo aliado de azul ([Lilith](https://forum-global-share.lilithgame.com/rok/post/1090898/?lang=en_US)). **Elijo el código naval**, porque GIMU va de barcos y porque el par verde y rojo es de los que Apple señala como difíciles para personas daltónicas ([Apple](https://developer.apple.com/design/human-interface-guidelines/accessibility)). La forma distinta cubre a quien no separe bien los colores. El tono importa: en Sea Power hay quejas de que las unidades rojas se leen mal en el mapa ([Steam](https://steamcommunity.com/app/1286220/discussions/0/4631483574657252281/)). Sobre el azul oscuro de GIMU, el rojo tiene que ser vivo y anaranjado. La niebla se cuenta en tres pasos copiados de Starsector: mancha con «?», luego silueta y luego ficha completa ([Fractal Softworks](https://fractalsoftworks.com/2015/04/13/sensors/)).

**Qué ha pasado.** World of Warships puede separar el aviso genérico de impacto en cuatro resultados, como penetración o rebote ([Wargaming](https://worldofwarships.com/en/news/game-guides/ui-w-ui/)). Call of Dragons destaca los golpes críticos en los números de daño ([1.0.17](https://callofdragonsguides.com/version-1-0-17-roots-of-war/)). Modern Warships avisa en pantalla cuando un misil te apunta, y la respuesta son señuelos ([reseña](https://m-s-y.com/en/app/review/modern-warships/)). Lo contrario es Rule the Waves 3, criticado porque su batalla se cuenta con una línea de texto ([Quarter to Three](https://forum.quartertothree.com/t/rule-the-waves-3-technology-warfare-and-the-ocean-but-this-one-goes-up-to-1970/158803?page=3)). Hoy GIMU se acerca demasiado a eso.

**Propuesta: el recorrido completo de un misil.**

| Momento | Qué se ve y se oye |
|---|---|
| Sale | Fogonazo, humo y sonido de lanzamiento |
| Viene hacia ti | Tarjeta del grupo en rojo, flecha en el borde, cuenta atrás «Impacto 0:18» y aviso sonoro |
| Lo derriban | Destello blanco azulado, sonido distinto e insignia «Derribado» |
| Da en el blanco | El barco parpadea en blanco, sale el número, la barra cae de golpe y una sombra la sigue. Columna de humo |
| Hunde | Explosión grande, cámara lenta de un instante, vibración, y mancha de aceite que se queda |

**No pasarse también es un dato.** Un experimento con **3.018 jugadores** vio que tanto la falta de efectos como el exceso empeoran el tiempo de juego y la experiencia; ganaron los niveles medio y alto ([Kao, 2020](https://www.sciencedirect.com/science/article/pii/S1875952118300879)). Era un juego de acción, así que en GIMU sirve de orientación, no de prueba. La sacudida actual ya es suficiente. Falta todo lo demás, y **lo primero es el sonido**, porque hoy no hay ninguno: mar de fondo, radio, lanzamiento, impacto y derribo.

Una condición técnica: el dibujo del mapa usa capas intermedias y desenfoques al acercarse a una ciudad, y Flutter avisa de que esas capas salen caras en móvil ([guía de rendimiento](https://github.com/flutter/website/blob/main/sites/docs/src/content/perf/best-practices.md)). Se quitan antes de añadir efectos, o el juego irá a tirones.

## Menos leer: fichas con imagen y un arranque que se juega

**El texto no enseña.** El codiseñador de Into the Breach cuenta que los probadores leían tres frases sobre un arma y seguían sin entenderla; su regla fue sacrificar ideas buenas en favor de la claridad ([Game Developer](https://www.gamedeveloper.com/design/-i-into-the-breach-i-dev-on-ui-design-sacrifice-cool-ideas-for-the-sake-of-clarity-every-time-)). George Fan, de Plants vs. Zombies, pone el límite en **ocho palabras en pantalla** ([notas de su charla](https://notes.hamatti.org/sources/talks/how-i-got-my-mom-to-play-through-plants-vs.-zombies)). GIMU abre con unas 85 palabras repartidas en cinco pantallas.

**Propuesta: los primeros diez minutos.** Cada momento enseña una sola cosa, y los botones aparecen cuando hacen falta.

| Minuto | Qué hace el jugador | Qué aparece |
|---|---|---|
| 0 a 1 | Ya está en el mar. Arrastra su barco hacia un humo en el horizonte | «Arrastra tu barco» |
| 1 a 3 | Toca a un enemigo débil, ataca y lo hunde con todos los efectos | Tarjeta de enemigo |
| 3 a 4 | Su capitán sube de nivel y elige una de dos mejoras | Ficha de capitán |
| 4 a 6 | Contesta su primera llamada de radio y sigue el encargo acelerando el reloj | Radio, encargo y velocidad |
| 6 a 10 | Repara en puerto, suma un barco y ve la celebración | Puerto y flota |

La muerte del almirante y el origen de la palabra «gimu» se cuentan por radio durante esos diez minutos, con un retrato delante.

**Fichas.** XCOM 2 deja elegir una de dos habilidades en cada rango ([StrategyWiki](https://strategywiki.org/wiki/XCOM_2/Ranger)). World of Warships: Legends organiza a sus comandantes en cuatro filas fijas, un rasgo propio y dos ayudantes ([WoWS Builds](https://www.wowsbuilds.com/guides/commander-builds)). A Starsector se le reprocha que cuesta comparar armas ([foro oficial](https://fractalsoftworks.com/forum/index.php?topic=14267.0)). **Propuesta:** el barco, bien grande y sobre agua, ocupa el 40 % de arriba. Debajo van cuatro o cinco barras con icono, y cada mejora muestra en verde o rojo cuánto cambia. Abajo, un solo botón dorado. La historia del barco y sus datos técnicos pasan a «Más». El reparto exacto conviene contrastarlo con capturas de Genshin, porque ninguna fuente lo describía. **Hacen falta retratos**: hoy no hay ninguno, y son lo que más aporta a la radio, los capitanes y los encargos.

**Radio y puerto.** En FTL, tener cierta tripulación o equipo abre respuestas especiales, las «opciones azules», que suelen salir mejor que las normales ([wiki de FTL](https://ftl.fandom.com/wiki/Random_Events)). Propongo copiarlas: si tu capitana es diplomática, sale una respuesta más con su cara. En Pirates!, llegar a una ciudad ofrece pocas opciones, y «Atacar» queda en gris si te falta tripulación ([wiki de Pirates!](https://sidmeierspirates.fandom.com/wiki/City)). El puerto de GIMU puede funcionar así: Reparar, Alistar, Zarpar, y lo bloqueado con su motivo en una línea.

**Encargos y premios.** Genshin marca el destino en el mapa y enseña la guía en el mundo solo cuando estás a 50 metros o más ([wiki de Genshin](https://genshin-impact.fandom.com/wiki/Quest/Menu)). En World of Warships hubo jugadores confundidos porque la experiencia final y la base salían en pestañas distintas ([foro oficial](https://forum.worldofwarships.eu/topic/56983-personal-score-vs-team-score-how-does-this-work/)). Por eso propongo dar un único total. El dinero vuela al contador sin parar el juego, un encargo cumplido enseña un cartel de dos segundos y **solo el ascenso ocupa la pantalla entera**: sello, sonido y «Ya puedes mandar 5 barcos». Todo se salta con un toque y nada grande interrumpe un combate.

## Lo que no hay que copiar de los grandes

Rise of Kingdoms y compañía también acumulan vicios. Un crítico de Age of Empires Mobile dice que podía pasar de 30 a 60 minutos tocando puntos rojos sin parar ([MassivelyOP](https://massivelyop.com/2024/11/14/fight-or-kite-age-of-empires-mobile-is-a-gacha-encrusted-overmonetized-monstrosity/)). Quedan fuera las columnas de eventos y tiendas, las varias monedas, el chat fijo y los puntos rojos que no piden una decisión. También se descarta encoger paneles de PC: en Medieval II para iPhone, el de formaciones tapa tanta pantalla que cuesta usarlo ([TouchArcade](https://toucharcade.com/2022/04/12/medieval-2-total-war-mobile-review-iphone-ipad-pro-android-kingdoms-expansion-multiplayer-controls-icloud-sync/)). Y copiar no garantiza el aplauso. El rediseño de Clash of Clans recibió quejas por los toques de más, y Supercell las reconoció ([Supercell](https://supercell.com/en/games/clashofclans/blog/news/weve-revamped-the-clash-of-clans-user-interface/)).

Se copian la colocación, los gestos y las reglas. No se copian los iconos, los dibujos, los sonidos, las tipografías ni los logotipos de nadie: eso trae problemas legales y además dejaría a GIMU pareciendo un clon barato.

## Conclusión

Lo más incómodo del resultado es que a GIMU no le falta sistema de juego. Le falta mostrarlo: capitanes, averías, niebla y defensa antimisiles ya están programados, pero el jugador se entera leyendo. Eso abarata el arreglo, porque el trabajo pendiente es sobre todo de dibujo, sonido y colocación. También fija una prueba sencilla para cada pantalla nueva: si quitas el texto y no se entiende qué pasa, no está terminada.

Antes de cerrar el diseño visual falta un paso que esta investigación no pudo dar: **mirar los juegos**. Bastan seis capturas: Rise of Kingdoms con una tropa elegida y en vista lejana, Call of Dragons en batalla, el nuevo Clash of Clans, World of Warships Blitz en combate y la ficha de personaje de Genshin. Con ellas delante se ajustan medidas y colores. El orden de la lista solo cambiaría si, al probar los cuatro primeros puntos en un móvil con alguien que no conozca el juego, esa persona siguiera sin saber qué tocar.
