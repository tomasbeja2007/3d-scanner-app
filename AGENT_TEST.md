# Agent test — 5 estate agents, one flat each

Goal: find out whether a working estate agent can scan a real flat, without help, and send something a
buyer would open. Run it after the device test in FIRST_BUILD.md passes.

## Who
Five agents who list flats in Lisboa / Almada / Porto, not friends of the team. Mix:
- 3 who use the phone in Portuguese (pt‑PT), 2 who use it in English
- at least 2 who have never used a 3D tour tool, at least 1 who has (Matterport, Ricoh, etc.)
- each brings a listing they have keys to, ideally a T1–T3 of 50–120 m²

Give them a borrowed iPhone 13 Pro or newer with the build installed, demo home deleted, their contact
card **not** filled in. Do not explain the app. Observe; only step in if they are stuck for 3 minutes.

## Script (≈ 45 min per agent)
1. "Imagina que acabaste de angariar este imóvel. Usa a app para preparar o material para o anúncio."
   / "You have just taken on this listing. Use the app to get the material ready for the ad."
2. Let them scan the whole flat and take at least one 360° photo. Note time per room.
3. "Envia a planta e a visita para ti próprio por WhatsApp." / "Send yourself the floor plan and the
   tour on WhatsApp."
4. On a laptop, open the tour they received; ask them to show you the living room in 360°.
5. Measure two rooms with a laser meter; compare with the app's m².

## Five questions (ask in their language, after the task)
1. O que esperavas que acontecesse quando tocaste em "Terminei esta divisão"? / What did you expect when you tapped "Done with this room"?
2. Em algum momento não sabias o que fazer a seguir? Onde? / Was there a moment you didn't know what to do next? Where?
3. Mandavas esta planta a um cliente tal como está? O que mudavas? / Would you send this floor plan to a client as it is? What would you change?
4. Quanto tempo poupava isto numa semana normal? / How much time would this save you in a normal week?
5. Se a app deixasse de existir amanhã, o que perdias? / If the app disappeared tomorrow, what would you miss?

## Success criteria
| Measure | Pass |
|---|---|
| Agents who finish scan → share with no help | ≥ 4 of 5 |
| Median time per room (scan + review) | ≤ 90 s |
| Area error vs laser on measured rooms | ≤ 5 % on ≥ 8 of 10 rooms |
| Tours that open offline on the laptop and show the 360° | 5 of 5 |
| Agents who say they'd send the plan as is (Q3) | ≥ 3 of 5 |
| Crashes / lost rooms | 0 |
| Copy issues noted (English in pt, Brazilian words, unclear wording) | 0 blocking |

## What to record
Screen recording (with consent), time per room, every hesitation > 5 s, every "Scan again", the
exported files (keep them), the laser readings, and the agent's words for each question, verbatim.
Turn the top 5 problems into tickets before the next build.
