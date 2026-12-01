#!/usr/bin/env bash
shopt -s checkwinsize
(:)                                  # инициализировать COLUMNS
exec 3<>/dev/tty

declare -A WIDTH_CACHE

_dsr_reply() {
	local ch
	REPLY=''
	while IFS= read -rsn1 -t 1 ch <&3; do
		[[ $ch == R ]] && break
		REPLY+=$ch
	done
	[[ $REPLY == *$'\e['* ]] || return 1
	REPLY=${REPLY#*$'\e['}
}

# measure STRING -> W ; 0=ok, 1=нет ответа, 2=упёрлось в край
measure() {
	local s=$1 col
	if [[ -z $s ]]; then W=0; return 0; fi

	if [[ -n ${WIDTH_CACHE["$s"]+x} ]]; then
		W=${WIDTH_CACHE["$s"]}
		return 0
	fi

	printf '\e[s\n\e[?7l\e[1G%s\e[6n\e[2K\e[?7h\e[u' "$s" >&3
	_dsr_reply || { W=-1; return 1; }

	col=${REPLY##*;}
	if (( col >= COLUMNS )); then
		W=-2
		return 2
	fi

	W=$(( col - 1 ))
	WIDTH_CACHE["$s"]=$W
}

# fit_prefix STRING BUDGET -> K (символов), FW (его ширина)
fit_prefix() {
	local s=$1 budget=$2
	local lo=0 hi=${#s} mid rc
	K=0; FW=0
	while (( lo <= hi )); do
		mid=$(( (lo + hi) / 2 ))
		measure "${s:0:mid}"
		rc=$?
		(( rc == 1 )) && return 1          # терминал молчит — не угадываем
		if (( rc == 0 )) && (( W <= budget )); then
			K=$mid; FW=$W
			lo=$(( mid + 1 ))
		else
			hi=$(( mid - 1 ))
		fi
	done
}

s='中文abc👨‍👩‍👧xyz'
for b in 0 1 2 3 4 5 6 7 8 9 10 12; do
	fit_prefix "$s" "$b"
	printf 'budget=%2d K=%2d W=%2d [%s]\n' "$b" "$K" "$FW" "${s:0:K}"
done
