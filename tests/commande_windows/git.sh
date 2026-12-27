#!/bin/sh
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_PREFIX
where=$1; cd "$2"; shift 2
/usr/bin/git "$@" > "$where/out" 2> "$where/err" < /dev/null
echo $? > "$where/fini.tmp"; mv "$where/fini.tmp" "$where/fini"
