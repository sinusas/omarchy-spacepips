#!/bin/bash
# limited-read.sh LIMIT COMMAND [ARGUMENT...]    what the command prints
# limited-read.sh LIMIT --file PATH              what is in the file
#
# At most LIMIT bytes, in at most 5 seconds. The bar reads through this, so that nothing large ever
# gets into the shell's memory. Exit status: 0 = that was all of it, 3 = there is no such file,
# anything else = too large, too slow, failed or not a regular file: not to be used.
set -o pipefail
limit=$1
shift
if [[ $1 == --file ]]; then
  [[ -e $2 ]] || exit 3
  [[ -f $2 ]] || exit 4
  set -- cat -- "$2"
fi
# The second head sees whether anything is left; the command is ended by its closed pipe.
timeout -k 1 5 "$@" </dev/null 2>/dev/null | {
  head -c "$limit" && (($(head -c 1 | wc -c) == 0))
}
