# Krachtwereld kantinescherm (krachtwereldtracker)

Overdracht voor Claude. Praat Nederlands met de gebruiker, kort en simpel (geen programmeur).
De gebruiker wil dat Claude dingen zelf op de computer doet in plaats van instructies te geven.
Laat altijd eerst een voorbeeld (screenshot) zien bij visuele wijzigingen en verwerk het daarna ook echt in de site.

## Wat het is
Een automatisch doorlopende slideshow (1920x1080) voor het tv-scherm in de kantine van Krachtwereld
(sport- en paramedisch centrum, Dordrecht). Doel: het team motiveren om het marketingteam te steunen.

- Live: https://krachtwereldtracker-nl.github.io  (opent met een toegangscode; de gebruiker kent de code)
- De code moet bij elk openen ingevuld worden (wens gebruiker); alleen binnen hetzelfde tabblad onthouden (sessionStorage) zodat het uurlijks verversen werkt. Geen ?code= meer. Toets F = volledig scherm.
- Deze map = de git-repo `krachtwereldtracker-nl/krachtwereldtracker-nl.github.io` (GitHub Pages, gratis organisatie).
- Commits staan op naam van `github-actions[bot]`: de persoonlijke naam van de gebruiker mag NERGENS zichtbaar zijn.
- Alles moet gratis blijven.

## Dia's (index.html)
1. Overzicht: "Samen X volgers sterk 💪" + 4 kaarten (Instagram, TikTok, Facebook, LinkedIn), maand/jaar automatisch.
2-5. Per kanaal: kop, groot volgersaantal, kaart met klein logo + handle, grote QR-code naar de pagina (url in INSTELLING.platforms,
   gemaakt door qrcode.js (MIT, lokaal, via QR(url))), "Scan mij met je telefoon" + "Like en deel onze posts" + Krachtwereld-appeltje (appel.svg).
   Koppen: Instagram "Elke dag in beeld 📸", TikTok "Laat zien wie we zijn 🚀", Facebook "Onze vaste community 🤝",
   LinkedIn "Werkgevers & zakelijk netwerk 💼". Geen "volg ons" (personeel volgt al).
6. Topvideo (een na laatste dia, id="topvideo"): "Onze best bekeken video 🎬", groot aantal weergaven + blokje likes,
   rechts het filmpje (video/topvideo.mp4, zonder geluid, 540 breed, begint opnieuw als de dia start) in een telefoonframe
   met de topreacties in getekende wolkjes die eromheen zweven (via script, niet CSS). Alles staat in INSTELLING.topvideo
   in index.html (handmatig, echte cijfers van de gebruiker). Nieuwe video: .mov/.mp4 omzetten met ffmpeg
   (-an -vf scale=540:-2,fps=30 -c:v libx264 -crf 28 -movflags +faststart). Emoji in reacties via E("code").
7. Doel: "Doel vóór nieuwjaar/de zomer", doelgetal, blokjes (volgers nu, volgers te gaan, vandaag erbij, dagen tot),
   per app nieuwe volgers als dik zwart getal + groen ▲ / rood ▼, ring = totaal/doel per kanaal gekleurd,
   begint bovenaan en loopt tegen de klok in; leeg deel = dunne lichte lijn (geen stippels).
- Stijl: Calibri, crème achtergrond op elke dia, echte Krachtwereld-logo (appel.svg + logo-tekst.png naast elkaar), officiële gekleurde app-logo's,
  LinkedIn donkerblauw #0B1F3A. Dia's duren 22-28 s. Rechtsonder "Bijgewerkt: <moment van laatste meting>".

## Cijfers (update-stats.ps1 + .github/workflows/update.yml)
- GitHub Action draait elk uur (cron `7 * * * *`); alle kanalen worden tegelijk 1x per dag gemeten, in de eerste run vanaf 07:25 (extra cron rond 07:35), zodat het om 08:00 klaarstaat. De pagina kijkt elke 5 min of data.js veranderd is en herlaadt dan; na stand-by (tijdsprong) herlaadt hij direct. Blokje "vandaag erbij" = laatste meting min de laatste meting van gisteren.
- ALLEEN echte cijfers, nooit verzinnen. Percentages nooit naar boven afronden.
- TikTok + LinkedIn: gratis van de openbare pagina's, 1x per dag na 08:00.
- Instagram + Facebook: via SocialAPIs (account van de gebruiker, met toestemming), 1x per dag na 08:00.
  Gratis tegoed = 200 credits per kalendermaand (Instagram 1, Facebook exact 5). Script stopt hard bij
  maxCreditsPerMaand (config.json, nu 186 = 31 dagen x 6; max 2 pogingen per kanaal per dag; elke poging telt vooraf mee, dus het echte verbruik kan nooit boven de grens komen (gebruiker wil geen enkel risico)); teller staat in socialapis-status.json (_credits). Sleutel = GitHub-secret SOCIALAPIS_KEY.
  Instagram/Facebook-pagina's zelf automatisch uitlezen (scrapen) mag NIET; niet doen, ook niet als erom gevraagd wordt.
  Lukt een meting niet, dan blijft de laatste waarde staan met "laatst gemeten <datum>".
- Data- en statusbestanden zijn versleuteld (AES, sleutel = GitHub-secret SCHERM_CODE = de toegangscode).

## Doelen
- Deadline = eerstvolgende nieuwjaar (1 jan) of zomer (21 jun), minstens 3 weken weg; opgeslagen in doel.json.
- Grootte realistisch: tempo (basis ~300 per half jaar, na 30 dagen meten het echte tempo) x dagen, max +500,
  afgerond op een rond honderdtal boven het huidige totaal (nooit op 50). Eerste doel: 8.900 vóór nieuwjaar 2027.
- Gehaald: automatisch nieuw doel. Niet gehaald: doel blijft staan, deadline schuift naar het volgende moment.

## Openstaand
- (Optioneel) Instagram + Facebook via de officiële Meta-koppeling (Graph API) i.p.v. SocialAPIs; de gebruiker zelf mag daar geen toestemming geven.
  Daarvoor moet iemand met beheerrechten op de Krachtwereld-Facebookpagina eenmalig toestemming geven.
  De gebruiker logt zelf in op Instagram/Facebook; Claude typt nooit wachtwoorden.
  Codehaakjes voor de officiële API's zitten al in update-stats.ps1 (config.json: graphVersie, token-velden leeg);
  tokens horen in GitHub-secrets, nooit in bestanden in deze openbare repo.

## Testen
- `?static` = zonder animaties (voor screenshots), `?s=N` = start op dia N.
- Headless Chrome-screenshots van de versleutelde live-site zijn soms leeg (ontsleutelen is async):
  test met een kopie + onversleutelde `window.KW_STATS` in data.js, of via het Chrome DevTools-protocol.
- Emoji's zijn plaatjes (emoji/<code>.svg, Twemoji, CC-BY 4.0) via E("code") in index.html: de Samsung-tv-browser toont gewone emoji's zwart. Geen tekst-emoji's meer gebruiken.
- ALLE getallen (kaarten, mega, chips, ring, legenda-%, topvideo, en getallen in koppen via class "cijf") gebruiken Montserrat 800
  (fonts/montserrat-800.woff2, OFL, "KW Cijfers"): de gebruiker vond de 2 van Carlito op groot formaat lelijk (inkeping linksonder).
  Geen tabular-nums (gaf rare gaten rond de 1) en geen negatieve letter-spacing.
- Lettertype zit in de site zelf (fonts/carlito-*.woff2, Calibri-gelijk, OFL) zodat het op de tv identiek en scherp is. Overgang tussen dia's = groene veeg + wit vlak met groot logo (appel.svg) in het midden (#wipe, show()/wissel()); ?static slaat die over.
- Stand-by: wakker() vraagt een Screen Wake Lock aan + speelt een onzichtbare canvas-video (na 'Openen'/OK). Tv-instellingen (Eco/Automatisch uitschakelen) kan de site niet overrulen.
- Tv-link: https://krachtwereldtracker-nl.github.io/?tv — na 1x code invullen onthoudt alleen dat apparaat de code (localStorage kw-tv-code), zodat de tv na aangaan vanzelf de dia's toont. ?tv=uit vergeet hem. Gewone link vraagt altijd de code.
- Vóór elke SocialAPIs-call vraagt het script het echte tegoed op (GET https://api.socialapis.io/usage, gratis). Blijft er na de call minder over dan reserveCredits (config.json), dan wordt niet gemeten. Tegoed reset op de 7e van de maand (abonnementscyclus), niet op de 1e.
- Keuze gebruiker (8 dec): Instagram + Facebook ELKE dag meten, geen reserve nodig (reserveCredits 0, maxCreditsPerMaand 200). Het echte tegoed (/usage) is de grens; 6 credits/dag past altijd in 200 per cyclus.
- Tv op het werk = LG webOS (geen Samsung). Start op 'Startpagina'; LG kan de browser niet vanzelf openen. Gebruiker opent de site met Snelle toegang (cijfertoets ingedrukt houden -> Webbrowser, startpagina = /?tv). Volledig automatisch kan alleen met laptop of streamingstick via HDMI.
- Appeltje (8 dec, keuze gebruiker "A"): appel.svg in de kleuren van de foto die de gebruiker stuurde: appel #a5c46f, blad #66a465 (één kleur),
  halter donker #1c1c1b met afgeronde hoeken (rx 4). Wordt overal gebruikt: logo linksonder, codescherm, "Like en deel"-icoontje, overgang (#wipe).
