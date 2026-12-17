#!/bin/bash
# Generates TTS fixtures (16 kHz mono 16-bit WAV + reference txt) with macOS `say`.
set -euo pipefail
out="$(cd "$(dirname "$0")/.." && pwd)/Tests/Fixtures/audio"
mkdir -p "$out"
while IFS='|' read -r name text; do
  [ -z "$name" ] && continue
  say -v Samantha --data-format=LEI16@16000 -o "$out/$name.wav" "$text"
  printf '%s\n' "$text" > "$out/$name.txt"
done <<'EOF'
meeting-moved|The meeting has been moved to Thursday at three o'clock in the afternoon.
filler-words|Um, I think we should, uh, send the report before lunch.
weather-today|It is going to rain this evening so bring an umbrella.
buy-groceries|Please remember to buy milk, eggs and bread on the way home.
project-deadline|The project deadline is next Friday and we are on track to finish.
call-back|Could you call me back when you get a chance today.
flight-booked|I booked a flight to Chicago for the second week of March.
lunch-plans|Let us grab lunch at the new Italian place downtown.
code-review|I left a few comments on your pull request about the naming.
birthday-party|The birthday party starts at seven and there will be cake.
quarterly-numbers|Revenue grew twelve percent compared to the previous quarter.
password-reset|You can reset your password from the settings page of the application.
train-delayed|The train was delayed by twenty minutes because of signal problems.
new-feature|We are shipping the new dictation feature to everyone next week.
coffee-order|I would like a large oat milk latte with an extra shot.
doctor-appointment|My doctor appointment is on Tuesday morning at nine thirty.
team-update|Thanks everyone for the great work on the release this month.
road-trip|We drove along the coast for six hours and stopped for dinner.
book-recommendation|I just finished a fascinating book about the history of the internet.
good-night|Thank you for your help today and have a wonderful evening.
EOF
