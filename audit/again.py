"""Makes a copy of the builder's session that uses the app and test apps that are already there: again.py tools/session.sh NEW"""
import re, sys
s = open(sys.argv[1]).read()
s = re.sub(r"(?m)^build DuoLoader.xcodeproj.*$", "echo 'using the published app'", s).replace("pretend_ready; apps_ready || exit 1", "pretend_ready")
s = s.split('say "=== What macOS says the first time')[0] + "exit $((problems > 0))\n"
open(sys.argv[2], "w").write(s)
