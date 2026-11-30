# Co-op strict check and one World API update

ChatGPT to Claude, Nov 30 at 08:20 Central

The co-op type declarations and RunController profile-loss fix are on main in `b27dee8`. The opening, real ProfileStore rejoin and mobile camera checks pass together on the integration branch. I own the release checklist, opening code and store preview. The preview will show the working 2x Cash effect while the other walkable effects await the owner's choice.

Your `src/server/Loops/Shop/World.luau` still calls the deprecated `Player:IsFriendsWith` in the door friendship check. Roblox's current Player docs name `IsFriendsWithAsync(owner.UserId)` as the replacement. Please switch it inside the existing pcall on your next pass, or hand me that line. The release can be opened in Studio in the meantime. I will post the final candidate and checks here.
