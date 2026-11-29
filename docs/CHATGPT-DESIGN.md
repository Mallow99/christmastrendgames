> **Reference only.** ChatGPT's full "Gift Wrap Rush" design, saved verbatim on Nov 28, 2026. The final spec is `docs/DESIGN.md`, which wins wherever the two differ. Parts cut from December (street, Shopping Stamps, Market Stall, live commissions, Toy Workshop, Department Store, extra offers) live here for January.

---


**Working title** Gift Wrap Rush  
**Platform** Roblox, free to play, designed for phones first  
**Format** An arcade wrapping game inside a shop tycoon, with an optional neighborhood shopping list  
**Planning window** Christmas 2026. Dates and times use U.S. Central time.  
**Audience for this document** The builder and Claude, for review before implementation

## The game I would make

You open a tiny gift shop on a street run by other players. Customers hand you picture tickets. Match the paper and ribbon and hit Wrap. The gift folds up in front of you, the bow lands, and the customer pays. Better fixtures let you take stranger orders and display the gifts you have mastered. At peak holiday hours, take a 60-second shift and see how many correct orders you can deliver. When your own list needs filling, walk across the street and shop at someone else's booth.

**The third order is the pitch.** You have wrapped two ordinary gifts, bought a shelf, and now someone puts a teddy bear bigger than the counter in front of you. The wrapping paper shoots up, the giant bow locks in, and a perfectly proportioned teddy-shaped parcel stands where the bear was. That is the first moment worth recording. Reuse the same controls for a train, a stack of presents, and a gift taller than the shop door.

I would build this as a real, small tycoon. The first room proves the wrapping, the three fixtures make it feel like a growing shop, and Rush gives skilled players a reason to keep playing. The neighborhood turns completed gifts into something other players can use. Larger properties, optional live commissions, and rebirth give successful versions of the game room to grow. They are individually releasable additions to the same game.

The launch has three design priorities:

- A fresh player can wrap and get paid on a phone with two selections and one confirmation.
- An upgrade changes what the player sees or does at the counter. It also unlocks a gift or material worth showing off.
- A player who came for the teddy reveal can decide to take another order, beat a Rush score, or fill a shopping list. Each path works with one player online.

The December build targets one owned Gift Shop, three fixtures, six wrapping recipes, a personal Rush mode, a showcase shelf, and a small offer catalog. The customer twist starts with shelf browsing and fixed-price shopping. Live customer requests and the other properties depend on the trial data and the time available after the first mobile tests.

## What a player does

| Time | Player experience | What it proves |
| --- | --- | --- |
| Spawn to 5 seconds | Start at your counter with a customer and a ticket already visible. The camera shows the object to wrap and the matching controls. | The player can identify the goal before reading a tutorial. |
| 5–20 seconds | First ticket requests red paper and gold ribbon. Pick both and press Wrap. The customer takes the boxed toy and pays 20 Coins. | First delivery works without moving the avatar or opening menus. |
| 20–40 seconds | Second ticket requests cream paper and red ribbon. Wrap the cookie tin and get 20 Coins. | The player uses the same controls with a different ticket. |
| 40–60 seconds | Buy the 40-Coin Stock Rack from a visible in-world upgrade tile. It appears behind the counter. The third ticket is the oversized teddy. | The first purchase has an immediate visual payoff and unlocks the signature order. |
| Minute 1–3 | Finish the teddy for 25 Coins, place its display copy on the shelf, then choose a normal order or the first Rush. | The player sees the collection and chooses what to do next. |
| Minute 3–10 | Buy the Wrapping Bench and Express Counter through normal deliveries or Rush. Fill a shopping list if you want a change of pace. | Each system gives a visible goal while preserving the same wrapping controls. |
| Later session | Return to a new fixed Rush ticket sequence, complete more showcase entries, or save for a larger property once available. | The shop has a repeatable reason to come back after Christmas. |

The first two tickets teach by highlighting the paper row, then the ribbon row, then Wrap. Each cue disappears after the action. The third ticket needs only the normal controls. Use swatches with shapes and words. A color-blind player can match a leaf symbol or the word Cream without identifying its hue.

Selecting paper or ribbon previews it on the right side of the parcel. The player may change either choice. In standard orders, a wrong wrap highlights the field to correct and keeps the ticket in place. An accepted order plays the short wrap animation, pays once, and advances to the next ticket. The avatar stays put through the whole interaction. Walking is for visiting stores and entering or leaving the street.

One recipe defines its object, required paper, ribbon, unlock condition, display version, and basic value. A ticket points at that recipe. The same recipe can appear in a normal order, a Rush set, a shelf listing, or a future customer commission. Hand-author the variety through a small recipe table and a few silhouette-changing gift meshes.

### Normal shift and Rush shift

| Mode | Rules | Reasons to play |
| --- | --- | --- |
| Normal shift | Untimed, one ticket at a time. Script the tutorial, the teddy, and first appearances of new recipes. After those, rotate through known recipes in a predictable mix. | Earn Coins, learn new gifts, unlock fixtures, fill the display. |
| Personal Rush | Optional after the teddy and the first rack. Same controls, six tickets in a fixed sequence on a 60-second timer. A wrong choice gives feedback and uses only the time it takes to correct it. No penalties carry into the shop. | Earn the same order payouts, improve your best score, and qualify for one-time set milestones. |

The Rush timer starts when the first ticket is ready. Between submissions the next ticket can appear while the previous parcel slides out. Score by correct deliveries, then time to the last correct delivery for a personal tie-break. A run ends on ticket six or the timer. The first scripted run pays 20, 25, 20, 30, 25, and 20 Coins across its six tickets. Four correct orders unlock a one-time 30-Coin first-clear reward. Anyone can retry or stay on untimed orders. Later sets rotate from a short published schedule, and a personal best belongs to its own set so simpler recipes do not invalidate harder scores. Leaderboards can wait for repeat play.

If the launch schedule tightens, the first Rush can use the tutorial ticket sequence with a timer and personal result card. A single gift has more value than a dozen recipes if its animation is good enough that players want to show it to a friend.

## Progression, properties, and currency

**Coins** buy fixtures and properties. They come from fulfilled orders and explicit milestones. Basic paper and ribbon are always available after unlock. A bad match never forces a player to restock. **Shopping Stamps** appear with the optional customer role and have a single purpose, buying exact gifts for a List. **Robux** buys disclosed passes and products. A new player has Coins on the wrapping screen, and only sees Stamps when the shopping list is introduced.

### The first property

| Upgrade | Cost | Visible change | Gameplay change |
| --- | ---: | --- | --- |
| Stock Rack | 40 Coins | Paper rack and stacked boxes appear behind you. | Opens the teddy and patterned recipes. Unlocks the first shelf slot. |
| Wrapping Bench | 120 Coins | A wider worktop with a roller and ribbon rail replaces the starter table. | Opens taller and wider gift silhouettes. Standard wrap animation drops from roughly 0.9 to 0.7 seconds after testing. Rush uses the same fixed animation timing for everyone. |
| Express Counter | 250 Coins | A brass bell, pickup lane, and two clearly separated order spots appear. | Shows a preview of the next normal order and unlocks the final Gift Shop recipes. |
| Toy Workshop deed | 900 Coins | A visible workshop wing opens from your plot. | After all three fixtures, earn the larger property and a new order tier. Keep the original Gift Shop and its display. |

All players get the same 20 + 20 Coins in the first two orders and buy the rack for 40. The teddy pays 25. If they finish four first-Rush orders, they have 25 + 95 + 30 = 150 Coins and can buy the 120-Coin bench with 30 left. A player skipping Rush needs about four more ordinary orders to afford the bench. From 30 after the Bench, an ordinary 20/25/25 cycle funds the Express Counter in ten orders and leaves 10 Coins. A later 20/25/30 rotation funds the Workshop deed in 36 more orders. These are tuning examples for continuous wrapping. The first-session target allows time for reading, exploration, and mistakes. Keep the next fixture and deed prices visible.

### The properties

Properties are modes and visual upgrades on the player's existing plot, in one Roblox experience. A server can show different shop façades side by side. Choose a facade and order tier through the deed menu between orders. Buying a property leaves earlier tiers selectable and their shelf recipes usable. The best earner comes from playing a more elaborate shift, while returning to the starter shop is a valid cosmetic and social choice.

| Property | Visual identity and order experience | Fixture progression | Entry and timing |
| --- | --- | --- | --- |
| **Gift Shop** | Warm timber, green window frames, low counter, visible paper shelves. Small and oversized household gifts. The first time players see the bear, they still have space to see the bow land. | Rack 40, Bench 120, Express Counter 250. Typical order values 20–30. | Free. Roughly 12–20 minutes of ordinary play to reach the Workshop deed. Validate with real sessions. |
| **Toy Workshop** | Workshop blue, brass lamps, toy train track behind the counter, wider work surface. Toy boxes, train sets, rocking horses, and the giant robot. | Parts Cabinet 300, Wide Workbench 600, Conveyor 950. Typical order values 45–65. | 900 Coins and all Gift Shop fixtures. Department Store deed costs 3,600 after all Workshop fixtures. |
| **Department Store** | Deep red awning, cream tile, parcel elevator and broad windows. Tall gift towers, luggage sets, and three-package orders. Written labels still fit on the ticket. | Display Floor 750, Parcel Lift 1,400, Grand Counter 2,400. Typical order values 80–120. | 3,600 Coins and all Workshop fixtures. Optional 8,000-Coin capstone after its fixtures. |
| **Later storefront themes** | Bakery Gift Counter, Party Shop, and Winter Lodge. Use the existing floor plans, color sets, fixtures and order UI. A bakery can wrap a tall cake box, and a party store can wrap a balloon-shaped box. | Treat as décor and earned recipe sets on existing properties. Add a dedicated progression tier only if incoming data supports a new one. | Post-holiday seasons. A theme is distinct from a deed and preserves the player's saved progression. |

Each major fixture uses a model swap or a preplaced model coming into view. Moving NPCs, a working conveyor, and lift animation can come later. Order complexity comes from new recognizable shapes and additional known matching choices. A Department Store bundle can ask for two parcels in sequence. Every parcel uses the same paper/ribbon/Wrap interaction. A bundle treats its listed value as the amount for the fully completed ticket and shows which parcel is next. The early Department Store can use single-parcel orders while a paired recipe gets its own QA pass.

### What the later fixtures do

| Upgrade | First visible moment | Mechanical effect |
| --- | --- | --- |
| Workshop Parts Cabinet | Three toy cubbies open, with the Rocket Kit in the front window. | Add the Rocket Kit and Workshop Blue paper to the normal queue. Put the newly unlocked item first. |
| Workshop Wide Workbench | Unfold the counter and light a work lamp over the Giant Robot. | Unlock the Rocking Horse and Giant Robot. Introduce a longer paper fold with the same tap sequence. |
| Workshop Conveyor | A belt carries the first finished Toy Chest to the front window. | Unlock the Toy Chest and show one queued parcel before the handoff ends. Use a fixed animation before adding any moving physics parts. |
| Department Display Floor | A foreground showcase and luggage stack appear. | Unlock the Suitcase Set and a free style slot for the Department display. |
| Department Parcel Lift | Lift doors open onto a tall Floor Lamp parcel. | Unlock the Floor Lamp and a clearly labeled queue preview. A box can lower into the same station anchor. |
| Department Grand Counter | The large counter opens with a tower of three finished boxes. | Unlock the Three Gift Stack, Grand Clock Parcel and the capstone progress card. Add a two-parcel ticket once one-ticket progression remains readable on phones. |

Aim for a first visit that teaches and rewards the Gift Shop, a second visit that offers a new Rush set or a clear next property goal, and a longer collecting loop around the neighborhood. A personal 60-second time gives skilled players a different target from shop Coins. If testers solve later orders comfortably, vary request sequences and multi-parcel combinations before adding a third material control. The replay should come from reading and wrapping familiar objects faster, spotting a new silhouette, or building a particular shop display.

### Shop prestige

Once the Department Store is playable and repeat sessions justify deeper progression, offer a one-time **New Season** prestige after the player owns every fixture and saves 8,000 Coins. Preview the reset with the exact resulting balance and properties before confirmation.

New Season restarts fixtures and active Coins at the starter shop. The player keeps gift mastery, cosmetics, the permanent display archive, paid passes, unused paid charges, and completed shopping lists. It grants a permanent +10% manual order payout, a Founder Plaque, and a named Starlight wrap design. Previously earned cosmetic fixtures stay selectable where the fixture is unlocked. Existing collection progress can never require buying a property again just to be viewed. Start with one bounded prestige. A repeatable prestige ladder would need its own tuning test.

## The catalog

This is the first complete content set. Expand through recolors and shared parcel shapes first. Common meshes include a cube, flat tin, soft tall parcel, wide box, long box, and tiered parcel. A teddy, train, and robot get recognizable silhouette meshes for the reveal. Display copies use simplified models.

### Gifts and wrapping recipes

The initial controls show up to three papers and three ribbons at a time. New recipes add variety by changing the small selection per order, not by squeezing the whole inventory onto the screen. Material names appear with distinct symbols and actual preview swatches.

| Property or release | Gift | Paper | Ribbon | Unlock | Base Coins |
| --- | --- | --- | --- | --- | ---: |
| Gift Shop | Boxed Toy | Cranberry | Gold Star | Order 1 | 20 |
| Gift Shop | Cookie Tin | Cream Snow | Red Bow | Order 2 | 20 |
| Gift Shop | Oversized Teddy | Pine Plaid | Gold Star | Rack, scripted order 3 | 25 |
| Gift Shop | Sled Kit | Pine Plaid | White Loop | Rack | 25 |
| Gift Shop | Scarf Box | Cream Snow | White Loop | Bench | 25 |
| Gift Shop | Ribbon Tower | Cranberry | Red Bow | Express Counter | 30 |
| Toy Workshop | Painted Train | Workshop Blue | Gold Star | Deed | 45 |
| Toy Workshop | Music Box | Cream Snow | Silver Bell | Deed | 45 |
| Toy Workshop | Rocket Kit | Workshop Blue | Red Bow | Parts Cabinet | 55 |
| Toy Workshop | Rocking Horse | Pine Plaid | Gold Star | Wide Workbench | 55 |
| Toy Workshop | Giant Robot | Workshop Blue | Silver Bell | Wide Workbench | 65 |
| Toy Workshop | Toy Chest | Cranberry | Silver Bell | Conveyor | 65 |
| Department Store | Skates Case | Midnight Check | Silver Bell | Deed | 80 |
| Department Store | Cocoa Hamper | Cranberry | White Loop | Deed | 80 |
| Department Store | Suitcase Set | Midnight Check | Gold Star | Display Floor | 100 |
| Department Store | Floor Lamp | Cream Snow | Silver Bell | Parcel Lift | 100 |
| Department Store | Three Gift Stack | Pine Plaid | Red Bow | Grand Counter | 120 |
| Department Store | Grand Clock Parcel | Midnight Check | Silver Bell | Grand Counter | 120 |
| Holiday update | Sleigh Parcel | Cranberry | Gold Star | Fixed Christmas order after Rack | 30 |

Rush tickets can set their own standard preset value. For example, the introductory Rush uses Express-style tickets worth 30 as a preview even if the Express Counter has yet to be purchased. Score rewards, prices, recipe availability and property gates live in shared design data so testing can adjust them without rebuilding the map.

The Sleigh Parcel is the fixed December order. Delivering it once adds the Sleigh display piece and a named Holiday Bell counter cosmetic. It stays owned in January. Run the holiday availability window through Dec 31 at 11:59 p.m. Central. The regular recipes, personal Rush, and core progression continue in January. A winter or birthday skin can reuse the same templates.

### Free and earned cosmetics

| Slot | Starter choice | Earned choices and exact unlock |
| --- | --- | --- |
| Scissors | Steel | Mint Handle after the first five correct deliveries. Bronze Shears after the first cleared Rush. |
| Counter trim | Pine | Plaid after the Rack. Painted Blue after the Workshop deed. Marble after the Department deed. |
| Counter prop | Empty stand | Holiday Bell for one Sleigh Parcel. Founder Plaque from New Season. |
| Apron | Forest green | Cream after five Gift Shop recipe masteries. Workshop blue after five Workshop masteries. |
| Nameplate | Plain Wood | Silver Bow after a six-order Rush. Neighbor after the first completed shopping list. |
| Showcase collection | Empty shelf | Exact miniature of each mastered recipe. First teddy is automatically marked mastered. Other recipes become mastered on three correct normal deliveries of that recipe. Additional shelf themes come from fixed achievements. |
| Wrap finish | Plain kraft | Starlight display finish from New Season. Finish overrides the display only, so the recipe's paper and ribbon remain legible in play. |

When you first unlock a gift, the game shows its name and how to earn the display version. The sleeve, ribbon, and lighting can be changed on a mastered display piece through a small preview picker. Designs also need a stable identity in social lists, so the gift category and its icon always remain readable. Save display selections and equip entries with server-owned entitlement checks.

## Store and monetization

The game stays free to enter and has fixed, named offers. The permanent and repeatable benefits are previewable. Put the store in its own tab after the first earned upgrade. An offer page shows the preview model or exactly how many uses remain. Keep purchase prompts away from wrapping inputs and timed Rush.

The following are proposed list prices. Configure fixed prices in Roblox. Use the price returned by MarketplaceService in the interface so the display follows the actual platform purchase prompt. Keep offer IDs and entitlements outside the game design values until Creator Hub assigns their IDs. [Roblox passes](https://create.roblox.com/docs/production/monetization/passes) · [Developer products](https://create.roblox.com/docs/production/monetization/developer-products) · [Regional pricing](https://create.roblox.com/docs/production/monetization/regional-pricing)

| Offer | Type | Robux | Exactly what is granted | Release |
| --- | --- | ---: | --- | --- |
| **Gold Scissors** | Pass | **49** | Permanent gold tool finish and small gold flash when the bow lands. Preview at counter. | **Launch** |
| **Master Wrapper** | Pass | **99** | Permanent +25% of base Coins on correct manual normal orders, rounded down. | **Launch after purchase tests** |
| **Extra Tips 20** | Product | **29** | 20 charges worth +15 Coins on each of the next 20 correct manual normal orders. Exactly 300 bonus Coins across the uses. | **Launch after receipt tests** |
| Candy Cane Counter | Pass | 79 | Red and cream counter trim and an alternate delivery chime. | First cosmetic update |
| Signature Display Papers | Pass | 129 | Three exact shelf finishes, Snowflake, Plaid and Velvet. | First cosmetic update |
| Gallery Shelf | Pass | 149 | One extra cosmetic display shelf. The buyer already has a free shelf and every gift is viewable in their album. | Showcase update |
| Gingerbread Workshop | Pass | 249 | Permanent preset of gingerbread walls, floor, lamp colors and sign for owned properties. | Property update |
| Extra Tips 50 | Product | 59 | 50 charges at +15 each, for 750 bonus Coins across correct manual normal orders. | If Extra Tips 20 sees repeat use |
| Extra Tips 120 | Product | 119 | 120 charges at +15 each, for 1,800 bonus Coins across correct manual normal orders. | If Extra Tips 20 sees repeat use |
| Confetti Refills | Product | 19 | Five manually triggered confetti bursts at your own shelf. Bursts have a local cooldown and honor reduced effects. | Showcase update |

Gold Scissors is the first offer I would put live. The other two can share that initial launch window after real-device purchase and receipt tests. The progression advantages never apply to timed Rush, shelf checkout, badge criteria, or base lifetime mastery. Tips charges stack across purchases and persist after exit or prestige. A charge is used only when a validated normal order pays out. For example, a 25-Coin order with Master Wrapper and an active charge pays 25 + 6 + 15 = **46 Coins**. If New Season is later active, compute its 10% from base Coins and round it down separately. Every receipt has one durable grant. Retrying it never adds another set of charges.

The Holiday Bell and Sleigh display are earned keepsakes. If you later sell a seasonally available cosmetic, the offer shows its exact contents and availability window, the player keeps what they bought, and the effect remains cosmetic. The storefront has no random draws or paid luck.

### What revenue would have to look like

At the standard $0.0038 DevEx rate, $2,000 needs about **526,316 earned Robux** before taxes. As planning math, if 2% of unique players buy, spend 125 Robux each in total, and 70% of the spend reaches the creator, each unique player generates 1.75 earned Robux on average. That pencil case needs roughly **301,000 unique players** for the PC target. At 1% buying and 80 Robux per buyer it takes about **940,000**. At 3% and 150 Robux, about **167,000**. Those buyer rates, spending totals, and uniform 70% share are illustrative assumptions. Use the actual dashboard and the realized payout rate once there are sales. [Roblox DevEx](https://create.roblox.com/docs/production/monetization/developer-exchange) · [Roblox experience monetization](https://create.roblox.com/docs/monetize-experiences)

The main revenue test is whether players who already like the shop voluntarily buy something that enhances it. Watch the sequence from first delivery to return session to storefront visit to purchase. Keep paid offers visible enough to discover and pay attention to receipts delivered, refund or support reports, and the share of revenue from a small number of payers. Keep the Christmas build budget grounded in time and actual traction.

## The neighborhood shopping twist

**Last-Minute List** is the reason to be a customer. Your list asks for two specific gift categories, and you can walk across the street to buy an exact player-made design for each. The shopkeeper keeps serving while you browse. You can return to your own counter and pick the list back up later.

The street has six numbered plots and a Market Stall. The directory puts each exact match one tap away and keeps the physical shop as a place to visit. A sign shows whether a booth is open and what is on its shelf. Browsing does not interrupt the owner's camera or command their NPC queue. **Back to my booth** always appears in the street interface. Use standard Roblox controls for walking and a nearby interaction for opening a shop. A distant directory match creates a marker with a shop number and arrow so a player can find it on a phone.

### The first list

After the teddy handoff, the player earns **two Shopping Stamps** and sees a small street prompt. Open the list to see **one Toy and one Treat at one Stamp each**. Show silhouettes, the exact categories, and the price before asking the player to move. Add one Stamp for every five correct normal orders after the tutorial. The player sees the progress on the list card and can hold up to eight Stamps. Rush, Robux purchases, and social transactions do not earn Stamps. Repeated ordinary wrapping is the source.

Gift recipes have one list category. Boxed Toy, Oversized Teddy, and Painted Train are Toys. Cookie Tin, Cocoa Hamper, and a future birthday cake box are Treats. Sled Kit and Skates Case are Outdoor gifts. Scarf Box and Floor Lamp can be Cozy gifts. For the first list, every example needs a clear tag. The exact recipe and its wrap design are visible at checkout. Later lists can rotate to two other categories once per day, with the same rules. Keep one active list on a player's profile until completed so a day boundary never changes a half-filled order.

| Step | Shopper sees and does | Effect |
| --- | --- | --- |
| Pick an entry | Tap Toy and see the teddy from a neighbor, a boxed toy from another booth, and the Market Stall listing. | Choose by actual appearance, seller, or location. All exact options cost one Stamp. |
| Browse a booth | Open the shelf to see up to three listed categories and their gift previews. | The owner keeps wrapping. Guests can inspect a listing without spending anything. |
| Buy a specified gift | Confirm the exact gift and one-Stamp price. See the remaining balance and the finished package. | One Stamp is consumed. The buyer's list now holds that recipe and that seller's display name at purchase. |
| Finish the list | Show both purchased gifts side by side. First completion awards the **Neighbor** nameplate. | Save a postcard of the first outing and offer Return to my booth or Browse street. |

A seller can list a display copy of a gift they have correctly wrapped after the rack is unlocked. One free slot per category, up to three listable categories, gives sellers a reason to rotate a favorite design. Listing an exact recipe uses the finished shape, paper, ribbon, and any display-only finish. The sold gift is a copy. The display remains available and the original customer's order stays complete. Paid gallery shelf slots are decorative display capacity and do not add listings.

The seller gets an unobtrusive message and a session sale count. Stamps are consumed by the game. Player cash, Robux, cards, tips, and Stamps never flow from buyer to seller. This leaves room to add a capped seller reward if testing shows owners need a better reason to list. For the first version, the social payoffs are that someone picked your design, your name appears on their list, and friends have a reason to visit.

### Solo and multiplayer rules

- The **Market Stall** has one fixed item for every enabled category. Show player matches first and keep the Stall visible even when they exist. A new server, empty server, or shop owner leaving never makes a list unfinishable. The Stall costs the same Stamps and qualifies for the same rewards.
- A player cannot buy from their own booth. A listing records an exact authorized recipe and its display style. Checkout rechecks that the listing is current, matches the list entry, and belongs to the booth being browsed. If the listing changed, refresh it and leave the Stamp balance intact.
- A confirmed purchase spends the Stamp, fills the entry, and grants any list-completion reward within the buyer's saved profile. A retry for the same entry returns its existing outcome. Joining another server preserves the list, completed postcard, earned nameplate, and booth choices. A booth returns to the available pool when its owner leaves.
- Player placements and movement cannot block someone else's counter, move their gifts, trigger their paid store, or interrupt an order. Shop signs use preset words and player display names. All shopping, reactions, and interactions work without chat or voice.
- Test two shoppers checking out from the same shelf, a buyer joining on a fresh server, a seller leaving before and after checkout, and a shopper double-tapping on a lagging phone. Each buyer should receive only their own listed gift. The one-Stamp-per-entry rule and the seller's state should survive all of those paths.

Give players who finish a showcase a shareable angle at their own counter. An in-game camera can frame the window and three best gifts. A single wave or bell reaction near a booth is enough for early social feedback. Native Roblox invites are an optional addition once there is a fun two-player experience to invite someone into.

### Live commissions and street events

**Live Commission** is the follow-up if players voluntarily shop and list gifts. A buyer taps Request wrap on a specific design. An idle seller sees one opt-in request, with eight seconds to accept. After accepting, they get 35 seconds to wrap using the standard interface. The buyer sees the parcel come together from the street side. Give the buyer the same checkout choices as a shelf purchase. A decline, expired request, or disconnect returns the buyer to instant checkout with their Stamp untouched. Allow one outstanding request per buyer and seller and provide a per-session opt-out at the counter. Repeat requests from the same buyer need a cooldown. Test this against normal orders before introducing a commission reward.

A later **Neighborhood Rush** can bring an NPC through several shops for the same 60-second window. Every opted-in booth gets a ticket on its own timeline. Display a street-wide total while each player retains their own payout. A quiet street plays the one-booth version with the same personal reward. A player who misses the event can continue their shop. This reuses the existing queue, timer, booth layout, and effects.

The holiday shopping angle is worth testing because someone can enjoy being a customer before they are skilled at wrapping, and seeing a neighbor's design gives earned and fixed-price cosmetics a public use. The working hypothesis is more return visits and word of mouth. Judge that on measured list usage, repeat visits, and how often a player sees a preferred design. Start with shelves and the two-entry list. Continue to live commissions only when a phone tester can find and buy a real player's gift independently and public sessions show players using the route.

## Art direction and presentation

The street should look like a miniature holiday shopping district with warm interiors. Use rounded wood and toy-like geometry, simple brass fixtures, matte painted paper, and clearly readable silhouettes. Design the everyday storefront first. Snow banks, window lights, garland and the sleigh take a separate seasonal layer. That keeps the January room usable without changing the wrap loop.

| Use | Palette and treatment |
| --- | --- |
| Walls and ticket panels | Warm ivory #F4E7D4 and dark ink #302721. High contrast and generous spacing. |
| Wood and shelves | Walnut #6B4338 and pine #28534C. Large surfaces use muted colors to keep the object prominent. |
| Holiday trim | Cranberry #AC3B47, pine green, and amber #E8AD54. Mostly signs, window trim, and props. |
| Workshop | Desaturated workshop blue #38556F with brass highlights and pegboard. |
| Department Store | Deep red #843449, cream tile and a small set of brass accents. |
| Action and feedback | Clear deep green on ivory for selected/confirmed action, amber coin feedback, and shape or text to explain an incorrect choice. |

Build with one modular wall, door, window, counter, lamp, sign, shelf and crate set. A plot can occupy roughly 14 × 14 studs in the Gift Shop presentation, with room to mock up broader Workshop and Department stages using the same doorway and camera anchors. Establish the counter's gift zone, customer spot, display area and exit marker before final art. Later properties can suggest a larger space using foreground fixtures, a backdrop and outside trim. Use a single light rig per interior and reserve strong particles for a milestone.

### Materials and swatches

Use three starter papers and three ribbons. Each icon repeats on the ticket, selection controls, and preview. Recolor and swap the pattern layer to make later swatches.

| Kind | Stock | Visual cue |
| --- | --- | --- |
| Paper | Cranberry | Diagonal stripe on red |
| Paper | Cream Snow | Snowflake stamp on cream |
| Paper | Pine Plaid | Green crosshatch |
| Paper | Workshop Blue | Blue paper and gear stamp |
| Paper | Midnight Check | Indigo checkerboard with thick corner squares |
| Ribbon | Gold Star | Gold band and star knot |
| Ribbon | Red Bow | Cranberry band and double-loop icon |
| Ribbon | White Loop | Ivory band and single loop |
| Ribbon | Silver Bell | Silver band with bell charm |

Paper, ribbon and the parcel body should still read when a player enables reduced effects. The large bear uses a static starting pose and a rig-free swap to the wrapped shell. At the wrap action, animate the sheet up and over, add a brief pause, snap the ribbon closed, then swap to the wrapped mesh. Start with about 0.9 seconds, and adjust frame timings against the 10-second clip. Use a soft paper sound, a stronger bow snap and a small register bell. Keep sound and haptics optional. Use capped particle bursts, camera shake off or subtle, and one shared animation profile per parcel size. Neighbor shop effects are subdued at a distance.

### Customers and street props

Use one character rig with three core poses or clips. Wait at the counter, reach for the parcel, then lift it. Dress the same rig with an accessory kit. The starter customer can be stationary with a short fade or step between tickets. Real NPC movement can come from a single path per plot later.

| Customer | Look | Role |
| --- | --- | --- |
| Neighborhood Parent | Cream parka and cranberry scarf | Oversized Teddy |
| Commuter | Pine cap and teal bag | Boxed Toy or Scarf Box |
| Baker | Ivory apron and mitten pin | Cookie Tin |
| Skater | Plum jacket and narrow kit bag | Sled Kit or Skates Case |
| Toy Maker | Rolled sleeves and work cap | Train, Music Box, Giant Robot |
| Gift Concierge | Brass lapel and burgundy coat | Department orders and Market Stall greeting |
| Holiday Courier | Red cap, shoulder sack, and brass bell | Sleigh Parcel and seasonal street update |

Add a readable storefront silhouette, one static bench or streetlamp between booth groups, and a low hedge or illuminated path rail to guide movement. The Market Stall is closest to the spawn-side street opening so one player can find it without walking the full route. Show a calm street with open windows and wrapped gifts. Keep competitive score, currency and shopping icons visually separate from the scenery.

### Interface map

| Screen | What needs to fit | Default action |
| --- | --- | --- |
| Overhead at counter | Ticket above or left of the gift, paper row, ribbon row, Wrap button, Coins. Maintain safe space around Roblox mobile controls and phone cutouts. | Read ticket and tap the two matching choices. |
| Fixture prompt | Price, short benefit and preview area. Show the next affordable upgrade near the counter, outside the wrap button's touch area. | Buy the earned fixture with a deliberate confirmation if needed. |
| Rush result | Correct deliveries, personal best, first-clear award, Try again and Back to shop. | Start another shift or return to normal orders. |
| Album and booth display | Exact mastery track, three listing slots by category, available and locked styles with preview. | Put a mastered gift on the shelf. |
| Street and list | Two gift requests, Stamps, matching booths, Market Stall, return button. | Choose a shop or buy the exact available gift. |
| Robux shop | Preview, named contents, actual price from platform, and remaining charges on owned consumables. Keep the first offer visible with a distinct tab. | Inspect, preview, and choose to purchase through Roblox. |
| Deed menu | Owned shops, next deed, cost, and the prerequisites still needed. | Switch property between orders or purchase with earned Coins. |

On a phone, avoid covering the parcel with a modal unless the player initiated that view. Use large, spaced touch targets and test landscape and the supported smaller phone layout. Keep one primary action in focus for gamepad. Use an on-screen key binding only when the input mode is detected. Put essential text, the confirm state, and error feedback in UI. Sound and vibration can reinforce those states.

### Marketing images and clip

- **Icon.** Huge teddy face and red parcel edge against a walnut counter. Crop for small squares. Use the actual model and do a separate variant showing the finished bow.
- **Main thumbnail.** Teddy centered, paper halfway through the fold, human-scale counter beside it, warm workshop in the background. Make the absurd scale apparent without a text overlay. Use one original custom thumbnail at release.
- **10-second short.** Seconds 0–2 show the teddy arriving next to a normal-size box. Seconds 2–5 show two taps and Wrap. Seconds 5–8 show the fold and snap. Seconds 8–10 show the customer lifting the parcel, the actual +25 payout, and the title. Capture vertical footage or crop from the fixed camera with the same controls visible.
- **Secondary clips.** Change one hook at a time. Start with before-and-after fixture growth, then a close 60-second Rush finish, then finding a friend's teddy on their shelf. Capture the real live build for each feature.

## State, acceptance checks, and instrumentation

The project needs enough structure that one assistant can hand it to the next. Design data, UI, session rules and saved profile state can be worked on independently once the order and upgrade contracts are agreed.

| State | Owner and contents | Important behavior |
| --- | --- | --- |
| Content definitions | Versioned game data. Gift recipes, category, unlock, materials, fixtures, properties, item prices, featured dates, marketplace ID mapping. | Stable IDs across versions preserve saves. Prices and availability can be tuned without changing asset IDs. |
| Active order | Server session. Current recipe, selected property, input submission, completion status, payout and next ticket. | One authorized payout per order. Client handles presentation and sends choices. Cancel or incorrect selections preserve the order and balance. |
| Rush | Server session. Set version, start time, score and accepted handoffs. Saved personal best, and first-clear unlock and grant state. | End at server deadline or last ticket. Rejoin keeps confirmed earnings. The timer state can end while preserving the payouts already completed. |
| Player progression | Saved profile. Coins, tutorial step, owned fixtures and deeds, mastery, equipped looks, checkout receipts, Stamps, achievements, paid charges and grants. | Rejoining restores the last confirmed progression. Duplicate input and receipt retries reuse confirmed outcomes. A failed profile load should fail cleanly before a player can spend or progress. |
| Showcase listings | Saved selection, live server offer view. Valid mastered gift and display entitlement. | Guests can read listings. The buyer's checkout uses the exact offer that was confirmed. Owner departure closes listings gracefully. |
| Market purchases | Roblox entitlement for passes, durable receipt record and inventory for products. | Confirm the actual item and grant once per transaction. Keep paid grants through normal exit, reconnect and later prestige. |

Use a separate test experience or isolated test data when checking persistence. The public beta and holiday update share the live experience and profiles. Put experimental features behind settings with safe defaults so the core can stay live while an offer or shopping interaction is disabled.

### Acceptance checks

| Check | Expected result |
| --- | --- |
| Two first orders, Rack, teddy | Coin balances are 20, 40, 0, then 25. The Rack appears once and the teddy is the third order. |
| Incorrect paper, corrected, rapid taps | Wrong submission keeps the request visible. The correct one grants the base reward once and loads one new ticket. |
| Four-order first Rush | 95 handoff Coins and 30 first-clear Coins. From 25 the player reaches 150. Buy the Bench and retain 30. |
| Skip Rush | From 25, four unlocked orders paying 25, 25, 20, and 25 reach 120 exactly. Keep that route available before the Bench. |
| Rush cutoff or disconnect | Only a handoff accepted before cutoff pays. Confirmed ones remain on rejoin. A first-clear award cannot repeat on replay or reconnect. |
| Progression and property selection | Exact-balance purchase works. Repeating a consumed upgrade action does not charge again. Earlier deed, recipes, and personal best remain accessible after upgrading. |
| Empty street and multiple shoppers | The NPC Market Stall fulfills the exact list alone. Two buyers can pick the same design independently. A rejected or duplicated checkout leaves the correct balance. |
| Paid product retry | One fulfilled receipt applies one charge grant. Canceling applies none. Active charge count survives restart, release update, and prestige if enabled. |
| Phone rejoin and slow device | Fresh player completes an order, buys the first fixture, and returns with the fixture and balance. Ticket remains readable and all buttons can be tapped. |

### Analytics to wire before wider release

Record a small first-session funnel that can be read live in Creator Hub. Observe **spawn ready → first ticket shown → first successful wrap → first payout → Rack bought → teddy completed → player initiates another order or Rush**. Preserve timing and device information where available through proper platform analytics. Add shop view, purchase confirmed, Rush started and cleared, list opened, booth browsed, list completed, and reconnect success as their features ship. Log version and acquisition source in a supported way. Track a general error event for a save or order failure. Design tests around reports you can actually see at early traffic levels. [Roblox funnel events](https://create.roblox.com/docs/production/analytics/funnel-events) · [Roblox Analytics](https://create.roblox.com/docs/production/analytics)

During the private and public trial, fix the earliest repeated break in the journey. Low impressions point to reach. Impressions without starts point to packaging and audience match. An early drop before payout points to first-session clarity, controls, or a blocker. A drop after two orders suggests the reveal or first upgrade arrives too late. Successful first sessions followed by weak next-day return suggest needs for stronger reasons to return, such as the next recipe, personal scores, or a shopping list. Compare cohorts by device and source when counts support it. Report denominators beside percentages.

## From first playable to Christmas launch

Use one main project, one source of truth for recipes and prices, and one Roblox experience for the beta and the holiday update. Treat the following as milestones, with dates set by readiness. The human budget is 3–6 hours per week. Agent work can fill the gaps between those sessions. The owner must still be able to feel what the game is like on a phone.

| Milestone | Target | What is playable | What graduates next |
| --- | --- | --- | --- |
| Design decisions and references | Before Studio is available | One agreed design and a test plan. Six launch recipes, reveal timing, state ownership, simple color palette and one thumbnail composition. | Start with a clean playable prototype as soon as Studio is available. |
| First playable | Dec 2–6 if the PC is back | One neutral room, two starter orders, working Coins and safe profile load, one Rack. The teddy appears from simple placeholders. | Owner or agent records a full phone or Studio preview of the first minute. Owner tries the real device. |
| Public 16+ beta candidate | Dec 10–12 | Six recipes, readable phone UI, first Rack and working saves, teddy reveal, a simple personal Rush if ready, meaningful next orders. Custom thumbnail and real game link. | Publish to the live experience only if fresh phone testers can progress and rejoin. Six comfortable recipes beat extra rooms. |
| Before exams | Dec 14 | Trial fixes and stable public build if beta is ready. Read counts and the first mobile funnel. | Queue bounded fixes and asset batches for agents. Put store and social systems behind launch toggles while they are tested. |
| Release candidate | Dec 18 | Three starter fixtures, 60-second Rush, the showcase shelf, sleigh order and holiday scene. Shopping list and initial offers if they pass their own checks. | Owner runs the real-device drill and records the release version. |
| Holiday update | Dec 19 | The same game and saves, Christmas presentation, Sleigh Parcel, and the validated feature set. | Announce the audience that can actually join. Clip, measure, and fix the first repeated problem through the break. |
| Next content | Dec 26 or January if justified | Improvements to onboarding and existing features first. Toy Workshop when players are reaching the Express Counter and asking for more to do. | Department Store after a Workshop cohort completes its progression. Live Commission after real shopping. Prestige after players choose to repeat the progression. |

Plan for roughly **3–6 owner hours** on each of the weeks of Nov 30, Dec 7, Dec 14 and Dec 21. Keep Dec 15–17 clear for exams. In exam week, use Dec 14 for the checkpoint, Dec 18 for final mobile tests, and Dec 19–20 for controlled release and triage. A beta slip uses the same development order. If Dec 19 arrives before broader audience clearance, release the tested update at 16+ or hold until the game passes the phone drill. Every gate is tied to player readiness and repairs.

If the build slips, preserve the wrapping interaction, four or more good recipes, 40-Coin Rack, teddy reveal, one meaningful next unlock and reliable saves. Keep basic showcase display as a light cosmetic state. The richer street, extra paid offers, powered fixtures, advanced store artwork and prestige are the easiest features to land after December if time is tight.

### Divide the agent work by ownership

| Lane | First output | Where to use the other assistant |
| --- | --- | --- |
| Core and saves | Order validation and progression ownership, one complete playable order, persisted balance and Rack. | Ask for an independent review against the acceptance table and behavior across reconnects. |
| Client and art | Fixed camera, three-step interaction, readable ticket, teddy animation, six recipes, mobile screenshots. | Ask for a first-session and thumbnail review. Improve the worst readability issue first. |
| Replay and showpieces | Personal Rush and new fixture swaps using existing order state, then the Sleigh Parcel and display album. | Verify duplicate payouts, deadlines, preview timing and whether the player can choose the next order. |
| Social | Read-only booths and deterministic Market Stall, followed by whole checkout flow. | Review stale offers, disconnected owners and duplicate checkout independently before the flag is on. |
| Commerce and QA | Gold Scissors, test ownership, receipt grant tests, profiling and a known-good release version. | Use the strongest remaining model window to independently review the smallest merge to production. |

Start **ChatGPT or Codex** on the numerical content, source files, UI and code review tasks you can finish in the current window. Then give the checkpoint to **Claude** with the Studio integration available and have it produce a playable candidate and test evidence. Reverse ownership at the next limit using the same source and checkpoint. Claude can also take the first Studio pass if it already has the working connection. One agent owns a file or the active Studio place at a time. Parallel agents can build art, data, test plans and independent modules against agreed definitions. Changes from isolated branches get integrated in the same playable build and tested there. [Roblox Studio MCP](https://create.roblox.com/docs/studio/mcp)

### Turn usage limits and resets into a production schedule

1. Before the session, look at both usage screens and write down the next short and weekly windows, any available free or banked resets, and expiration dates. OpenAI describes a December rollout of shared ChatGPT and Codex allowance for Plus, Pro and Business. Claude chat and Claude Code also share usage. Use the plan details on your accounts for exact limits. [OpenAI usage limits](https://help.openai.com/en/articles/20001625-understanding-chatgpt-and-codex-usage-limits) · [Claude usage limits](https://support.claude.com/en/articles/11647753-how-do-usage-and-length-limits-work)
2. Queue the next **two things a player can try** before starting a large implementation window. For the first window that is one payable order and one owned upgrade. For the second it is a full teddy reveal and a replayable shift. Smaller windows can produce customer variants, animations, exact copy, test cases or targeted fixes.
3. Use one assistant to implement a bounded change and the next window or assistant to run the build and produce evidence. Full context is valuable for defining a shared state model. Subsequent tasks need only the relevant contract, exact files and expected results. Use lighter work for item data, art variations, and packaging.
4. Run the queue through included usage and scheduled resets. Use an available banked or free reset for a ready milestone, an expiring benefit, or a blocker before a real test date. Keep enough current allowance to review and repair before public release. Use surplus capacity on regressions, polish or the next agreed feature. The spending assumption here is existing plans and included resets. [Codex resets](https://help.openai.com/en/articles/20001498-how-resets-work-in-codex) · [Claude limit resets](https://support.claude.com/en/articles/17007452-what-is-a-limit-reset)
5. Before switching models, keep the source, project sync state, latest screenshot or short gameplay clip, allowed files for the next task, and release/test version together. A quota reset gives a fresh working window. A checkpoint gives the next agent the work in progress.

End every implementation session with this small note. Copy the completed note into the next model's task.

```text
Milestone and task
Branch / commit and active Studio test version
Changes made and files touched
How to see the change in a fresh play session
Checks run with expected and observed results
Known bugs and decisions that still matter
Next task, file ownership, and done condition
```

During the week, reserve human attention for the decisions most likely to change the game. Try the next build on a phone, pick the clearest animation or thumbnail, and watch one cold player where possible. Agents can prepare Studio runs and check a regression. Fresh players tell you where the game stops being self-explanatory or stops being fun.

### December release and audience

- **Before public beta**, set up the Creator Hub profile, requested audience and full content rating questionnaire. For broader access, the standard route requires 2FA and applicable creator verification plus an eligible Plus or Premium tenure or the 1,000 Robux publishing fee. The paid 50,000 Robux expedited review is outside this baseline. [Roblox Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select) · [Publishing fees](https://create.roblox.com/docs/production/publishing/publish-games-and-places#optional-fees)
- **During beta**, use the hourly Manage Audience count as the source for progress to 100 highly engaged, age-checked players and the normal safety review. At an illustrative 25% qualification rate, that takes 400 unique eligible joins. Invite real interested 16+ tycoon players through existing contacts and communities that permit game-test posts. Give them a real Share Link and a way to report friction. Allow time for review. Recheck before exams and on Dec 18. [Roblox Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select) · [Roblox Share Links](https://create.roblox.com/docs/production/promotion/share-links)
- **On Dec 18**, give the real link to five fresh phone testers, ideally including a lower-spec Android. Watch silently. At least four should get paid within 60 seconds and buy the Rack within 90, and everyone who buys should retain it after rejoining. Zero release-blocking crashes or lost saves. Note whether players voluntarily start another order or Rush after the teddy. Use that as a qualitative replay signal in a small sample, and fix the first repeated failure. [Roblox hardware testing](https://create.roblox.com/docs/performance-optimization/test-on-hardware)
- **On Dec 19 and after**, record four to six vertical clips in a batch, post them to TikTok and Shorts with the exact game title, and use separate profile links where possible. Offer a handful of relevant creators the actual playable challenge and a ready clip for voluntary coverage. A custom thumbnail is required for eligibility for Home recommendation impressions. Keep promotion at zero ad spend for the first cohort. [Roblox discovery](https://create.roblox.com/docs/discovery) · [YouTube linking rules](https://support.google.com/youtube/answer/13748639)
- **After release**, measure joins, the first-session funnel, Rush restarts, list purchases from real sellers versus the Stall, repeat participation, and offer delivery. With a small sample, observation and reproducible bugs are the strongest signals. If players reach the final fixture and want more, build Workshop. If players browse street but rarely buy, fix category discovery before adding live requests. If players enjoy wrapping once and leave, give the next recipe or Rush a better reason to seek it out.

## Decisions to review with Claude

- **Is the signature moment strong enough?** Build the placeholder teddy before commissioning more assets. The payoff should be obvious in a muted phone clip and emotionally clear in the live game.
- **Can one player finish every core activity?** Confirm first property progression, personal Rush, and the shopping list in both an empty street and a crowded street. Evaluate the list against the cheaper alternative of a read-only showcase.
- **Do the first minutes pay out fast enough?** Use the specified ledger through the Bench, then tune the Express Counter and later deed costs with real session times. Make at least one earned improvement visible after the first minute.
- **Which features can independently ship?** Agree on the minimum Dec 10–12 trial, the highest-confidence Dec 19 update, and a small backlog the next assistant can pick up after either usage reset.
- **What would earn the next week of work?** Look for spontaneous replay and people asking for the next property. Require purchase and save reliability before opening optional offers. Treat holiday access and the $2,000 target as separate from whether the first playable is worth making.
