

Notes from modding BG3's turn-based combat: what I tried, what I observed, and what I still only suspect.

![Concept sketch of the parry bar: a black track with a green zone, a small yellow zone on each side of it, and a line moving from right to left](Screenshots/parry-bar.svg)

```text
TurnStarted -> StartAttack -> [dodge window] -> AttackedBy
```

_Concept sketch. The bar is not built yet. The event names are the ones I logged in the console, and the dodge window is where the mod pauses combat._

**How to read the entries**

- **Observed**: I saw it myself, in my own tests, console output or reading.
- **Suspected**: a hypothesis I have not confirmed yet.

_Work in progress. New entries are added weekly._

## Entries

1. [The concept and the research link](#1-the-concept-and-the-research-link)
2. [Setup and the server/client model](#2-setup-and-the-serverclient-model)
3. [Mapping the combat events](#3-mapping-the-combat-events)
4. [Pausing combat](#4-pausing-combat)
5. [Input and the dodge window](#5-input-and-the-dodge-window)
6. [Bugs and lessons](#6-bugs-and-lessons)
7. [What a successful parry should do](#7-what-a-successful-parry-should-do)
8. [Partial-Dodge/Full-Dodge mechanic descision](#8-partial-dodgefull-dodge-mechanic-descision)
9. [Custom status and Bar UI](#9-custom-status-and-bar-ui)

## 1. The concept and the research link

_Week 1_

**Goal**

The reactive input mod gives the player the chance to change the outcome of an enemy attack by parrying or dodging. Baldur's Gate 3 attack animations vary in length and are not built for reactive inputs, so the mod pauses the enemy's attack and shows a black bar with a green part and two yellow parts while a line moves from right to left, indicating the dodge-parry window. The player has to react and press a button while the line is on green to parry, or on yellow to dodge. This mod will help me compare two versions of the same game, eliminating other factors that may affect flow, such as graphic styles, feedback and rewards.

**What I tried**

I'm going to try a fixed window for dodge and parry, mainly because the animations in this game are not built for reactive combat. Also, I can control the challenge by adjusting the window's duration.

**Observed**

I observed that many research experiments that compare flow between turn-based and real-time games compare different games. First, many other things can affect flow, as I mentioned earlier. Second, most of the studies compared both ends of the spectrum, real-time and turn-based. I couldn't find any research studying what happens with reactive turn-based combat.

![Diagram of the flow channel, with skill on the horizontal axis and challenge on the vertical axis. A diagonal band labelled flow channel runs between anxiety above it and boredom below it, and apathy sits in the low-skill, low-challenge corner.](Screenshots/flow-channel.png)

_Figure 1. The flow channel, with challenge plotted against skill._

**Suspected**

I suspect that players who strongly prefer turn-based combat will be thrown out of their flow channel towards anxiety as the challenge level increases. For players who prefer real-time combat, this mod may add a challenge that felt missing from turn-based games.

**Next step**

The first technical question: can an attack be held?

## 2. Setup and the server/client model

_Week 1_

**Goal**

Get a Script Extender mod running and learn how its server and client sides work. I come from C# and Unity and had no Lua or client/server experience.

**What I tried**

I installed Script Extender and BG3 Mod Manager, packed a small mod called `MySEMod`, and followed the community wiki tutorials. I used the Script Extender console to read what my scripts print.

**What happened**

The mod loaded and the console printed my load message. At first everything I wrote ran once, the moment the save started loading, because top-level code only runs then.

**Observed**

- Top-level code runs once, while the save loads. To react during play I have to register a listener, which the game calls later.
- The server and the client load separate scripts (`BootstrapServer.lua` and `BootstrapClient.lua`), and the console shows each one loading. The key-input event exists only on the client: subscribing to it from the server script printed "Attempted to subscribe to nonexistent event: `KeyInput`".
- The Script Extender documentation says the server and the client run separate Lua states, and recommends `NetChannel` for messages between them.

**Suspected**

- Single-player seems to run a server script and a client script side by side on my machine, since both load in the console. I haven't confirmed in the Script Extender documentation how this works.

**Next step**

Listen to combat events.

## 3. Mapping the combat events

_Week 2_

**Goal**

Find which events fire around an enemy attack, and in what order, to see where a mod could step in.

**What I tried**

I wrote a small logging helper, `ListenTo`, that registers a listener and prints each event's parameters. I used it on `EnteredCombat`, `TurnStarted`, `StartAttack` and `AttackedBy`, then started fights and read the console next to the combat log.

**What happened**

For an enemy attack the console showed the same order every time: `TurnStarted`, then `StartAttack`, then one or more `AttackedBy` events. The damage numbers in `AttackedBy` matched the combat log, for example 7 piercing and 4 thunder damage from one Thunderous Smite.

**Observed**

- `EnteredCombat` gives the object and the combat ID. It fires for every object that joins a combat, including camp torches, a chest and a firebowl, not only creatures.
- `StartAttack` has four parameters: the defender, the attacker's owner, the attacker and an action ID.
- `AttackedBy` has seven parameters, including the damage type and amount. One attack produces several `AttackedBy` rows: one for a condition such as Prone, one per damage type, and a closing row with 0 damage. They share the same action ID.
- `AttackedBy` already contains the damage amounts, even when I listen to it as "before", so it is too late to stop the hit there.

**Suspected**

- I haven't checked whether HP has already dropped when `AttackedBy` fires, or how much time passes between `StartAttack` and the damage.
- I haven't tested whether `StartAttack` fires for spells, ranged attacks or opportunity attacks.
- I read that Script Extender may have events that can prevent a damage effect before it applies, but I haven't confirmed that.

**Next step**

Look for something that can hold an attack, using `StartAttack` as the moment to do it.

## 4. Pausing combat

_Week 2_

**Goal**

Hold the enemy's attack long enough for the player to react.

**What I tried**

I found `Osi.PauseCombat` in the Osiris definitions and called it from a `StartAttack` listener, then called `Osi.ResumeCombat` on a timer. I also considered running the bar during the enemy's animation without pausing, but animation lengths vary too much for a fixed window, so I dropped that idea.

**What happened**

Pausing did not freeze the game. The animations kept running and the attack mostly did not happen. With a very short pause (100 ms), the enemy tried to attack several times without landing it, and then the next enemy's turn began. When combat resumed, the enemy started the attack again from the beginning, so `StartAttack` fired again and my code paused again each time. A counter that allows one pause per enemy turn, reset when the turn starts, fixed this: the attempt after the pause goes through.

**Observed**

- `PauseCombat` does not freeze the world. Animations kept playing.
- While paused, the attack mostly did not happen. It rarely did, and then its animation was visible.
- After a resume the enemy restarts the attack, so `StartAttack` fires again.
- With one pause per enemy turn, the attempt after the pause goes through.
- The player cannot move during the pause, because it is the enemy's turn.
- Community sources say Baldur's Gate 3 has no native pause. The mod Brawl (real-time with pause) temporarily changes the game state, and its page says actions started during its pause cannot be cancelled.

**Suspected**

- I think `PauseCombat` cancels the pending attack instead of freezing it, and the AI then retries. This fits everything I saw, but I haven't found documentation for it.
- I haven't tested multiattacks, opportunity attacks or spells, or how long the AI keeps retrying.
- The player sees a swing start and get cancelled before the real attack. This visible repeat may affect how clear the feedback is, which matters for flow.

**Next step**

Replace the timer with the player's key press.

## 5. Input and the dodge window

_Week 2_

**Goal**

Let a key press end the pause, but only while the dodge window is open.

**What I tried**

I subscribed to the client's key-input event and sent a message to the server through a `NetChannel` when Space was pressed. The server tells the client when the window opens and closes, the client only sends Space while it is open, and the server ignores any press outside the window.

**What happened**

Pressing Space during a pause sent the message and the server resumed combat. With a 2-second timeout the pause had already ended before I pressed Space, so the window length is a value I need to set deliberately.

**Observed**

- The key event exists only on the client. Its fields include Event ("KeyDown" or "KeyUp"), Key ("SPACE"), Repeat and Modifiers, plus `PreventAction` and `StopPropagation` functions.
- Each press gives a KeyDown and a KeyUp, so my check uses KeyDown, ignores Repeat and tests that Key is SPACE.
- Creating the same channel name twice in one Lua state fails with an "already registered" error.
- The server has the final say: it ignores a press when the window is not open, even if the client sends one.
- The Script Extender documentation says `WaitForRealtime` uses the real clock while `WaitFor` uses the game clock, and I read that the server ticks about every 33 ms. For a timing bar I should judge the key press on the client with a real-time clock.

**Suspected**

- I haven't checked whether Space already does something in the game during the window. The key event has `PreventAction`, which may help, but I haven't tried it.
- I haven't built the bar yet, so I don't know how accurately the client can judge the green and yellow parts.

**Next step**

Draw the bar and apply the parry or dodge to the attack.

## 6. Bugs and lessons

_Week 2_

**Goal**

Debug a language and an engine I did not know.

**What I tried**

I read each console error, found the line it pointed to, and fixed it. Later I reorganised the server script into a Config table, a State table, helper functions, handlers and one block at the bottom where everything is registered.

**What happened**

- `WaitForRealTime` was a nil value. The function is spelled `WaitForRealtime`. Lua is case-sensitive, and a missing field is just nil.
- `KeyInput` did not exist and the channel was already registered. Client code appears to have been in the server file, so the same channel was created twice. I moved it to `BootstrapClient.lua`.
- `ResumePausedCombat` was a nil global. I had registered the handler above the local function it calls, and a local only exists from the line where it is declared.
- The timeout fired during the next pause. An old timer kept running after its pause ended. Each pause now has an ID, and a timer only acts if its ID is still the current one.
- "String expected for argument 2, got nil" in `ResumeCombat`. A state field was spelled `pauseCombat` in one place and `pausedCombat` in another. Missing table fields return nil without an error.
- LOG was a nil value. The helper is called Log.
- A key press outside the window could set the dodge flag. I found this when reviewing the code, not in the console, and made the server check the window first.

**Observed**

- Most of my errors were small typos that failed silently, or only when that line ran. A compiled language like C# would have caught them earlier.
- Defining functions first and registering listeners last, in one block, avoids the ordering error.

**Suspected**

- There are probably bugs I haven't found yet, especially for multiattacks, opportunity attacks and spells, which I haven't tested.

**Next step**

Set up a Lua language server in VS Code, which underlines undefined names like LOG before I run the game.

## 7. What a successful parry should do

_Week 4_

**Goal**

Decide what a successful parry should do to the attack.

**What I tried**

I haven't built this yet. I compared three options: raising the defender's AC briefly, giving the defender an invulnerability status, or cancelling the enemy's retries so the attack never lands.

**What happened**

Not tested yet. My plan was to start with a temporary AC boost on the defender.

**Observed**

- A higher AC can't guarantee no damage, because a natural 20 hits whatever the AC. This is a standard D&D rule that I still need to confirm for BG3.
- The bg3.wiki lists an `IsInvulnerable` status property, which stops creatures with it from taking damage.
- Custom statuses are defined in data files (`Status_BOOST.txt`), not in Lua.

**Suspected**

- A status has to be applied before combat resumes, so it is in place when the enemy retries the attack. I haven't tested this.
- An AC boost only improves the player's odds, while invulnerability or cancelling the retries guarantees no damage. This may change how clearly players feel their timing mattered, and so their flow.
- Cancelling the retries would show several cancelled swings on screen, which could confuse the feedback.

**Next step**

Pick one option and test it. Decide whether a successful parry should guarantee no damage or only improve the player's odds.

## 8. Partial-Dodge/Full-Dodge mechanic descision

_Week 4_

**Goal**

What a perfect and good reaction should do

**What I tried**

I mainly compared two options for giving the player an effect: passives and statuses. Passives worked, but they don't give the player any visual feedback on what's going on, so I'm moving forward with statuses. I also tried to create my own custom status based on the original ones, but the game ended up applying the original to the player. Maybe it has something to do with the Stack ID.

**What happened**

Raising the player's AC didn't cut it, since a critical 20 still lands the attack. Passives didn't cut it either, since there was no visual feedback. Applying a status is the way to go, since the player can see text and animations on the screen.

**Observed**

- Raising AC is not good enough to dodge an attack.
- Applying Passives gives no visual feedback.
- Applying Statuses gives visual feedback.
- The "anatomy" of Statuses
  - Statuses have Stack IDs, so statuses with the same Stack ID cannot be applied at the same time.
  - The most important part of a status is "Boosts", which holds the functions that define what exactly the status can do.
- The Invulnerable status is good for a perfect dodge.
- The BG3 modding community helped me find the Warding Bond status. It halves the damage of an attack, but it also gives a +1 bonus to AC and saving throws, so the enemy attack can still miss.
- Resilience statuses were also working but there's a status for each type of damage and you can't apply more than one of them as they share the same stack ID

<img width="980" height="241" alt="image" src="https://github.com/user-attachments/assets/74e37e1a-3225-4d51-9ffa-173e3741a0b5" /> 

_Figure 2. Status "anatomy"._

**Suspected**

- I have to modify the Warding Bond status so it fits my needs.
- I could stack multiple statuses to counter Warding Bond's AC and saving throw bonus, but I'm not sure about Stack IDs and how exactly they work yet.

**Next step**

Try to create a custom status, and if that doesn't work, apply another status to counter Warding Bond's bonus.

## 9. Custom status and Bar UI

_Week 5_

**Goal**

1) Create custom statuses to be applied when perfect dodge, good (partial) dodge, missed dodge.
2) Create a basic UI with a bar.

**What I tried**

I started by changing the StackID of my custom status and adding different Boosts to the custom statuses, to see how each combination behaved in-game. I then added a UI bar for the dodge window, using the [ExtIdeHelpers.lua file from Norbyte's BG3SE repository](https://github.com/Norbyte/bg3se/blob/main/BG3Extender/IdeHelpers/ExtIdeHelpers.lua) as a reference for the available API. Finally, I connected the server and client sides: the client shows and hides the bar, and the server applies the correct status until the turn ends.

**What happened**

The custom statuses now work. They inherit values such as icons and boosts from the original statuses, and I only changed the StackID name and the boosts. The UI bar appears when the dodge window opens and closes when the player gives an input or the window times out. The server sends the duration of the window to the client, and the client sends back the tier of the dodge (missed, good or perfect). The server then applies the matching status for that tier.

**Observed**

To get a partial dodge I defined my own status, PARTIAL_DODGE, with its own stack ID and the boosts Resistance(All, Resistant) and AC(-100). It halves incoming damage and makes the attack always hit, and it worked reliably in game. Its display name and description, however, still appear as "not found" despite a correctly converted localization file, so this remains an open issue. The UI was built with the Script Extender's IMGUI library, which offers windows, buttons and progress bars but no drawing primitives. I developed it iteratively with Claude, which helped me find the right library calls, while I tested every step in game. The timing bar is therefore a row of coloured segments that is rebuilt every frame, with a thin white segment standing in for the moving line. This was a workaround for the missing drawing tools, not a deliberate design choice.

**Suspected**

I suspect that the "not found" text on PARTIAL_DODGE comes from a mismatch between the handle or version in the status file and the localization file, or from the game loading a different copy of the mod's pak. I plan to test this by using a vanilla handle on the status to see whether the text resolves. Finally, the bar currently interrupts only basic attacks, and I may keep it that way. I suspect that interrupting every enemy action, spells included, could break the pacing and cause fatigue over a long fight.

**Next step**

Fix description and display naming of custom statuses.
Check if it's possible to change the UI design.

## Sources and tools

- [Baldur's Gate 3 Script Extender](https://github.com/Norbyte/bg3se) by Norbyte, including its API documentation
- BG3 Mod Manager by LaughingLeader, for installing and packing the mod
- [BG3 community wiki](https://wiki.bg3.community), for the Script Extender tutorials
- The Osiris event and function definitions (Osi.Events.lua) by LaughingLeader, and the "Osiris Functions" list by Liareth
- [bg3.wiki, Status properties](https://bg3.wiki/wiki/Status_properties) and [Conditions](https://bg3.wiki/wiki/Conditions)
- Brawl, a real-time-with-pause mod for Baldur's Gate 3 on Nexus Mods
- [BG3 Search Engine] (https://bg3.norbyte.dev/search) by Norbyte, for searching the game files
- [bg3se/BG3Extender/IdeHelpers/ExtIdeHelpers.lua] (https://github.com/Norbyte/bg3se/blob/main/BG3Extender/IdeHelpers/ExtIdeHelpers.lua) by Norbyte.

## How I worked

I used Claude, as a guide while learning the Script Extender, and to draft the entries after the first one from my experiment notes and console output. I ran every experiment, collected the output, and made the design decisions myself.
