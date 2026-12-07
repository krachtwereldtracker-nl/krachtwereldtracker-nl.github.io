# Krachtwereld kantinescherm (krachtwereldtracker)

Overdracht voor Claude. Praat Nederlands met de gebruiker, kort en simpel (geen programmeur).
De gebruiker wil dat Claude dingen zelf op de computer doet in plaats van instructies te geven.
Laat altijd eerst een voorbeeld (screenshot) zien bij visuele wijzigingen en verwerk het daarna ook echt in de site.

## Wat het is
Een automatisch doorlopende slideshow (1920x1080) voor het tv-scherm in de kantine van Krachtwereld
(sport- en paramedisch centrum, Dordrecht). Doel: het team motiveren om het marketingteam te steunen.

- Live: https://krachtwereldtracker-nl.github.io  (opent met een toegangscode; de gebruiker kent de code)
- `?code=XXXX` in de link onthoudt de code in de browser. Toets F = volledig scherm.
- Deze map = de git-repo `krachtwereldtracker-nl/krachtwereldtracker-nl.github.io` (GitHub Pages, gratis organisatie).
- Commits staan op naam van `github-actions[bot]`: de persoonlijke naam van de gebruiker mag NERGENS zichtbaar zijn.
- Alles moet gratis blijven.

## Dia's (index.html)
1. Overzicht: "Samen X volgers sterk 💪" + 4 kaarten (Instagram, TikTok, Facebook, LinkedIn), maand/jaar automatisch.
2-5. Per kanaal: kop, groot volgersaantal, kaart met logo + handle + "Like en deel onze posts" + Krachtwereld-appeltje (appel.png).
   Koppen: Instagram "Elke dag in beeld 📸", TikTok "Laat zien wie we zijn 🚀", Facebook "Onze vaste community 🤝",
   LinkedIn "Werkgevers & zakelijk netwerk 💼". Geen "volg ons" (personeel volgt al).
6. Doel: "Doel vóór nieuwjaar/de zomer", doelgetal, blokjes (volgers nu, volgers te gaan, vandaag erbij, dagen tot),
   per app nieuwe volgers als dik zwart getal + groen ▲ / rood ▼, ring = totaal/doel per kanaal gekleurd,
   begint bovenaan en loopt tegen de klok in; leeg deel = dunne lichte lijn (geen stippels).
- Stijl: Calibri, crème achtergrond op elke dia, echte Krachtwereld-logo's (logo.png), officiële gekleurde app-logo's,
  LinkedIn donkerblauw #0B1F3A. Dia's duren 22-28 s. Rechtsonder "Bijgewerkt: <moment van laatste meting>".

## Cijfers (update-stats.ps1 + .github/workflows/update.yml)
- GitHub Action draait elk uur (cron `7 * * * *`); alle kanalen worden tegelijk elke 2 uur gemeten; per dag bewaart history de laatste meting. Blokje "vandaag erbij" = laatste meting min de laatste meting van gisteren.
- ALLEEN echte cijfers, nooit verzinnen. Percentages nooit naar boven afronden.
- TikTok + LinkedIn: gratis van de openbare pagina's.
- Instagram + Facebook: staan stil op de laatste meting (3.180 / 4.457 op 7-12-2026) met "laatst gemeten"-label.
  SocialAPIs is bewust ontkoppeld: dat is het privé-account van de gebruiker en mag NIET gebruikt worden.
  Instagram/Facebook-pagina's automatisch uitlezen (scrapen) is niet toegestaan; niet proberen.
- Data- en statusbestanden zijn versleuteld (AES, sleutel = GitHub-secret SCHERM_CODE = de toegangscode).

## Doelen
- Deadline = eerstvolgende nieuwjaar (1 jan) of zomer (21 jun), minstens 3 weken weg; opgeslagen in doel.json.
- Grootte realistisch: tempo (basis ~300 per half jaar, na 30 dagen meten het echte tempo) x dagen, max +500,
  afgerond op een rond honderdtal boven het huidige totaal (nooit op 50). Eerste doel: 8.900 vóór nieuwjaar 2027.
- Gehaald: automatisch nieuw doel. Niet gehaald: doel blijft staan, deadline schuift naar het volgende moment.

## Openstaand
- Instagram + Facebook weer automatisch en gratis maken via de officiële Meta-koppeling (Graph API).
  Daarvoor moet iemand met beheerrechten op de Krachtwereld-Facebookpagina eenmalig toestemming geven.
  De gebruiker logt zelf in op Instagram/Facebook; Claude typt nooit wachtwoorden.
  Codehaakjes voor de officiële API's zitten al in update-stats.ps1 (config.json: graphVersie, token-velden leeg);
  tokens horen in GitHub-secrets, nooit in bestanden in deze openbare repo.

## Testen
- `?static` = zonder animaties (voor screenshots), `?s=N` = start op dia N.
- Headless Chrome-screenshots van de versleutelde live-site zijn soms leeg (ontsleutelen is async):
  test met een kopie + onversleutelde `window.KW_STATS` in data.js, of via het Chrome DevTools-protocol.
