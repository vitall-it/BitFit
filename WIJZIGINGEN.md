# Wat is er nieuw in BitFit

De nieuwste versie staat bovenaan. BitFit werkt zichzelf bij; installeren en meer informatie: https://bitfit.vitall.nu

## BitFit 0.84 (19-12-2026)
- Nieuw: het Keuringsrapport, de APK van je pc op één scherm. Per onderdeel de uitslag en een oordeel: in orde, gratis winst, veiliger, let op of aanschaf loont. Het rapport staat bovenaan in de zijbalk en is het eerste wat je ziet.
- Hardware (processor, geheugen, schijven, videokaart, beeldscherm, accu, aansluitingen), veiligheid (BIOS, virusscanner, firewall, updates) en onderhoud (opstarten, opruimen, geheugengebruik).
- Klik op een regel en dan op de knop om naar dat onderdeel te gaan.
- Knop "Gratis verbeteringen aanvinken": zet de updates en de veilige keuzes van Windows versnellen klaar; daarna Alles starten.
- Website vernieuwd: "Gratis APK en beurt voor je pc", met duidelijkere installatiestappen.

## BitFit 0.83 (18-12-2026)
- Maakt Windows geen nieuw herstelpunt (Windows maakt er hoogstens één per 24 uur), dan meldt BitFit dat, en zegt het welk herstelpunt er wel is. Lukt een herstelpunt helemaal niet, dan vraagt BitFit zoals eerder of je toch wilt doorgaan; bij de wekelijkse stille run komt er een melding.
- Geeft de PowerShell-module van winget een fout, dan leest BitFit de lijst met programma's uit winget zelf. Zo staat elk programma apart in de lijst, ook als die module het niet doet.

## BitFit 0.82 (18-12-2026)
- Software bijwerken toont nu ook per programma wat winget kan bijwerken op pc's zonder de PowerShell-module van winget. Eerst stond daar alleen "Alle programma's bijwerken", zodat één mislukt programma de hele regel liet mislukken.
- Hersteld: na het uitvoeren van Windows versnellen werden de herstelgegevens op sommige pc's niet bewaard ("Argumenttypen komen niet overeen"). Terugdraaien kon daardoor niet.
- Windows versnellen zoekt niet meer apart naar een BIOS-update terwijl Software bijwerken al bij Windows Update zoekt. Dat scheelde op een laptop zo'n 40 seconden.
- In het logboek staan de opstarttijden ("Opstart:") nu alleen bij het opstarten.

## BitFit 0.81 (18-12-2026)
- Mislukt het bijwerken via winget, dan noemt BitFit welk programma het was en welke foutcode het installatieprogramma gaf, met uitleg bij de bekende codes. Eerst stond er alleen de algemene foutcode van winget (bijvoorbeeld 0x8A15002C).

## BitFit 0.80 (17-12-2026)
- Sneller klaar na het opstarten: de softwarelijst en het zoeken naar updates beginnen meteen, samen met de hardware-info. Eerst wachtten ze daar zo'n 10 seconden op.
- Windows versnellen wordt vooraf bekeken zodra de softwarelijst er is, en wacht niet meer tot Windows Update klaar is met zoeken.

## BitFit 0.79 (17-12-2026)
- Windows versnellen laat zien hoe het geheugen er nu voor staat: hoeveel er in gebruik is, wat programma's hebben gereserveerd en welke programma's het meeste gebruiken. Is het krap, dan wordt die regel rood.
- Is het geheugen krap (80% of meer), dan noemt BitFit al programma's vanaf 300 MB om af te sluiten (anders vanaf 500 MB).
- Geheugencompressie uitgezet (bijvoorbeeld door een optimalisatieprogramma)? BitFit zet het weer aan, en zo nodig de service SysMain die daarvoor nodig is.
- Geen of een heel klein wisselbestand: BitFit laat Windows het weer zelf beheren. Dat voorkomt vastlopers en meldingen over onvoldoende geheugen.
- Beide instellingen zijn terug te draaien met Wijzigingen terugdraaien.
- Nieuw in het menu Meer: Wat is er nieuw (deze lijst).

## BitFit 0.78 (16-12-2026)
- Opstartscherm met springende stippen, net als in het BitFit-venster.
- De knop Snel onderhoud is weer weggehaald.
- Opnieuw zoeken naar updates na het bijwerken wacht hoogstens 2 minuten; daarna zoekt BitFit op de achtergrond verder.
- De regel Opnieuw opstarten komt niet meer uit de vorige uitslag, dus hij verdwijnt na een herstart.
- De tijdschatting ("nog ca. X min") valt niet meer weg en staat er alleen als er nog acties wachten.

## BitFit 0.77 (16-12-2026)
- Hersteld: 0.76 sloot direct na het opstartscherm.

## BitFit 0.76 (16-12-2026)
Met de wijzigingen van 0.75, die niet apart is uitgebracht.
- BitFit opent direct met de vorige uitslag (tot 14 dagen oud) en kijkt intussen opnieuw.
- Starten zonder UAC-vraag, via een taak in Taakplanner (aan of uit in het menu Meer).
- Windows versnellen wordt vooraf bekeken als BitFit niets anders doet.
- Opstartscherm terwijl BitFit laadt.
- Programma-updates (winget) staan er al terwijl Windows Update nog zoekt.
- Klaar-melding met geluid als een run langer dan een minuut duurde en je iets anders aan het doen was.
- Tijdschatting tijdens het uitvoeren: "nog ca. X min".
- Hardware versnellen: de regels per onderdeel zijn in te klappen; alleen groepen met veel snelheidswinst staan open.
- Nieuwe groep Componenten en poorten: wifi, netwerk, USB, Bluetooth, Thunderbolt/USB4 en beeldscherm (ververst het scherm langzamer dan kan?).
- Opruimen: oude Windows-versie (Windows.old) en de grootte van oude Windows-onderdelen (WinSxS).
- Software verwijderen: runtimes en onderdelen van Windows zijn verborgen; zelf programma's verbergen kan met de rechtermuisknop.
- Store-apps bijwerken staat na uitvoeren pas weer aan na een herstart van BitFit.

## BitFit 0.74 (16-12-2026)
- Hardware upgraden heet nu Hardware versnellen.
- Geheugen in één regel. Bij laptops kijkt BitFit of het geheugen vastgesoldeerd is, voordat het uitbreiden aanraadt.
- Nieuwe regels voor processor en videokaart: drivers, en hoeveel overklokken ongeveer oplevert.
- Het vak met uitleg heeft een vaste hoogte, met een schuifbalk als de tekst langer is.

## BitFit 0.65 tot en met 0.73 (13 tot 16-12-2026)
Samengevat; niet per versie bijgehouden.
- Versienummer teruggezet naar 0.65 (intern loopt het door).
- Bovenin het venster: schijven en videokaart. De gemeten schijfsnelheid wordt bewaard en staat bij Opslag, met advies over een trage schijf.
- Moederbord niet meer als snelheidswinst; wel controle op de nieuwste firmware. Bij geheugen: het precieze type, hoeveel er past en een uitlegfilmpje.
- Bij het installeren wordt BitFit aan Start vastgemaakt.
- Link Suggestie of vraag linksonder (opent je eigen mailprogramma).
- Downloads worden geteld via releases op GitHub (vanaf 0.68); de teller staat op de website.
- De prestatiegrafieken lopen altijd door.
- De accucontrole draait eens per week in plaats van bij elke start.
