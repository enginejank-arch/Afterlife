# AFTERLIFE Communication and Safety Design — Draft

**Status:** Design-only; no custom chat or moderation tooling exists.

## V1 communication defaults
- Keep Roblox TextChatService for all player-to-player text chat.
- No custom radio text, DMs, editable signs, bulletin boards or player-named structures.
- Voice chat is optional and never required.
- Fixed ping wheel phrases/icons only: Danger, Regroup, Objective, Resource, Need Help, Shelter, Extraction, Quiet, Follow.
- One-way developer-authored objective/status announcements are permitted.
- Preserve Roblox native report/block/mute controls.

## If editable text is ever added
Use TextService filtering for each submission, do not display if filtering fails, rate-limit to at least one minute per player, no reply features, strict length limits and owner/privacy review.

## Horror and accessibility
Atmospheric fear, readable telegraphs and environmental storytelling; avoid graphic realistic gore/torture/extreme violence. No required strobe or headphones. Critical cues have visual, caption/text and audio equivalents; reduced motion/shake and low-effects modes preserve information.

## Content maturity
Complete Roblox Content Ratings Questionnaire only after assets/content are final. No rating is selected in this draft.
