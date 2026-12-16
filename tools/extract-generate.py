import pathlib
import re
import sys

# RTS verbose report starts with the combinator file size line.
data = pathlib.Path(sys.argv[1]).read_bytes()
m = re.search(rb'(?m)^[ \t]*[0-9,]+ combinator file size\r?$', data)
sys.stdout.buffer.write(data[:m.start()] if m else data)
