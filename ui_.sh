# shellcheck disable=SC2034

SUCCESS=0
ERROR=1

# === INPUT ===
declare -A KEY_TABLE=(
	# ARROWS
	[$'\e[A']=UP       [$'\eOA']=UP
	[$'\e[B']=DOWN     [$'\eOB']=DOWN
	[$'\e[C']=RIGHT    [$'\eOC']=RIGHT
	[$'\e[D']=LEFT     [$'\eOD']=LEFT

	# NAVIGATION
	[$'\e[2~']=INSERT  [$'\e[3~']=DELETE
	[$'\e[H']=HOME     [$'\e[1~']=HOME   [$'\e[7~']=HOME [$'\eOH']=HOME
	[$'\e[E']=CENTER   [$'\eOE']=CENTER  [$'\e[G']=CENTER
	[$'\e[F']=END      [$'\e[4~']=END    [$'\e[8~']=END  [$'\eOF']=END
	[$'\e[5~']=PAGEUP  [$'\e[6~']=PAGEDOWN
	[$'\e[Z']=SHIFT+TAB

	# F1-F4
	[$'\e[11~']=F1  [$'\e[[A']=F1  [$'\eOP']=F1  [$'\e[P']=F1
	[$'\e[12~']=F2  [$'\e[[B']=F2  [$'\eOQ']=F2  [$'\e[Q']=F2
	[$'\e[13~']=F3  [$'\e[[C']=F3  [$'\eOR']=F3  [$'\e[R']=F3
	[$'\e[14~']=F4  [$'\e[[D']=F4  [$'\eOS']=F4  [$'\e[S']=F4

	# F5-F12
	[$'\e[15~']=F5  [$'\e[[E']=F5
	[$'\e[17~']=F6
	[$'\e[18~']=F7
	[$'\e[19~']=F8
	[$'\e[20~']=F9
	[$'\e[21~']=F10
	[$'\e[23~']=F11
	[$'\e[24~']=F12

	# OTHER
	[$'\r']=ENTER       [$'\n']=ENTER
	[$'\x7f']=BACKSPACE [$'\x08']=BACKSPACE
	[$'\t']=TAB         [' ']=SPACE
	[$'\e']=ESC
)

# INPUT -> SEQ from parent
_read_seq() {
	local char code
	
	IFS= read -rsn1 -d '' char || return $ERROR # cannot read
	SEQ=$char
	[[ $char == $'\e' ]] || return $SUCCESS # simple char

	IFS= read -rsn1 -d '' -t "0.05" char || return $SUCCESS # KEY:ESC
	SEQ+=$char
	[[ $char == '[' || $char == 'O' ]] || return $SUCCESS # not an escape code

	while IFS= read -rsn1 -d '' -t "0.01" char; do
		SEQ+=$char
		[[ $SEQ == $'\e[[' ]] && continue # linux tty codes
		printf -v code '%d' "'$char"
		(( code >= 64 && code <= 126 )) && break # char not from SEQ
	done
	return $SUCCESS
}

RE_MOD=$'^\e\[([0-9]*);([0-9]+)(.)$'
# SEQ -> NAME from parent (for table)
_extra_mod() {
	local seq=$1 p mod fin base_seq base bits prefix=''

	[[ $seq =~ $RE_MOD ]] || return 1
	p=${BASH_REMATCH[1]} mod=${BASH_REMATCH[2]} fin=${BASH_REMATCH[3]}

	case $fin in
		'~') base_seq=$'\e['"$p~" ;;
		Z)   base_seq=$'\e[Z' ;;
		*)   if [[ -z $p || $p == 1 ]]; then
				base_seq=$'\e['"$fin"
			else
				base_seq=$'\e['"$p$fin"
			fi ;;
	esac

	base=${KEY_TABLE["$base_seq"]-}
	bits=$(( mod - 1 ))
	[[ $fin == Z ]] && { base=TAB; bits=$(( bits | 1 )); }
	[[ -n $base ]] || { NAME=UNKNOWN; return 0; }

	(( bits & 8 )) && prefix+=META+
	(( bits & 4 )) && prefix+=CTRL+
	(( bits & 2 )) && prefix+=ALT+
	(( bits & 1 )) && prefix+=SHIFT+

	NAME=$prefix$base
}

ABC="abcdefghijklmnopqrstuvwxyz"
CTRL_EXTRA='\]^_'
RE_POS=$'^\e\[([0-9]+);([0-9]+)R$'
# SEQ -> NAME from parent (general)
_key_name() {
	local seq="$1" char code
	NAME="UNKNOWN"

	if [[ $seq =~ $RE_POS ]]; then
		NAME="POS:${BASH_REMATCH[1]};${BASH_REMATCH[2]}"
		return
	fi

	if [[ -z $seq ]]; then
		NAME=CTRL+SPACE
	elif [[ -n ${KEY_TABLE["$seq"]+x} ]]; then
		NAME=${KEY_TABLE["$seq"]}
	elif (( ${#seq} == 1 )); then # CTRL+ASCII
		printf -v code '%d' "'$seq"
		(( code >= 1  && code <= 26 )) && NAME="CTRL+${ABC:code-1:1}"
		(( code >= 28 && code <= 31 )) && NAME="CTRL+${CTRL_EXTRA:code-28:1}"
		(( code > 31 ))                && NAME=$seq
	elif [[ $seq == $'\e'? ]]; then
		char=${seq:1:1}
		if [[ -n ${KEY_TABLE["$char"]+x} ]]; then
			NAME="ALT+${KEY_TABLE["$char"]}"
		else
			printf -v code '%d' "'$char"
			(( code >= 1 && code <= 26 )) && NAME="CTRL+ALT+${ABC:code-1:1}"
			(( code >= 28 && code <= 31 )) && NAME="CTRL+ALT+${CTRL_EXTRA:code-28:1}"
			(( code > 31 )) && NAME="ALT+$char"
		fi
	else
		_extra_mod "$seq"
	fi
}

keyboard_reader() {
	local SEQ NAME

	while _read_seq; do
		_key_name "$SEQ"
		case "$NAME" in
			POS:*) printf '%s\n' "$NAME" ;;
			*)     printf 'KEY:%s\n' "$NAME" ;;
		esac
	done

	printf 'OFF:KEYBOARD\n'
}
# === INPUT ===

# === TICKER ===
FPS=30
ticker() {
	local t us ret
	us=$(( 1000000 / FPS ))
	printf -v t '%d.%06d' $(( us / 1000000 )) $(( us % 1000000 ))

	local nofd
	exec {nofd}<> <(:)

	printf "TICK\n"
	while true; do
		 IFS= read -r -t "$t" -u "$nofd"; rc=$?
		(( rc <= 128 )) && { printf 'ERROR:TICKER\n'; return 1; }

		printf "TICK\n"
	done

	printf "OFF:TICKER\n"
}
# === TICKER ===

# === ANSI ESCAPE CODES ===
declare -r ESC=$'\e'

declare -r CURSOR_HIDE="${ESC}[?25l"
declare -r CURSOR_SHOW="${ESC}[?25h"
declare -r CURSOR_SAVE="${ESC}[s"
declare -r CURSOR_RESTORE="${ESC}[u"

declare -r SCREEN_CLEAR_AFTER="${ESC}[0J"
declare -r SCREEN_CLEAR_BEFORE="${ESC}[1J"
declare -r SCREEN_CLEAR="${ESC}[2J"
declare -r SCREEN_CLEAR_LINE_BEFORE="${ESC}[0K"
declare -r SCREEN_CLEAR_LINE_AFTER="${ESC}[1K"
declare -r SCREEN_CLEAR_LINE="${ESC}[2K"

declare -r CURSOR_HOME="${ESC}[H"
declare -r ALT_SCREEN_ENTER="${ESC}[?1049h"
declare -r ALT_SCREEN_EXIT="${ESC}[?1049l"
declare -r WRAP_OFF="${ESC}[?7l"
declare -r WRAP_ON="${ESC}[?7h"

declare -r RESET="${ESC}[0m"
declare -r BOLD="${ESC}[1m"
declare -r DIM="${ESC}[2m"
declare -r ITALIC="${ESC}[3m"
declare -r UNDERLINE="${ESC}[4m"
declare -r BLINKING="${ESC}[5m"
declare -r REVERSE="${ESC}[7m"
declare -r STRIKETHROUGH="${ESC}[9m"

declare -r FG_BLACK="${ESC}[30m"
declare -r FG_RED="${ESC}[31m"
declare -r FG_GREEN="${ESC}[32m"
declare -r FG_YELLOW="${ESC}[33m"
declare -r FG_BLUE="${ESC}[34m"
declare -r FG_MAGENTA="${ESC}[35m"
declare -r FG_CYAN="${ESC}[36m"
declare -r FG_WHITE="${ESC}[37m"
declare -r FG_DEFAULT="${ESC}[39m"

declare -r BG_BLACK="${ESC}[40m"
declare -r BG_RED="${ESC}[41m"
declare -r BG_GREEN="${ESC}[42m"
declare -r BG_YELLOW="${ESC}[43m"
declare -r BG_BLUE="${ESC}[44m"
declare -r BG_MAGENTA="${ESC}[45m"
declare -r BG_CYAN="${ESC}[46m"
declare -r BG_WHITE="${ESC}[47m"
declare -r BG_DEFAULT="${ESC}[49m"
# === ANSI ESCAPE CODES ===

# === INTERNAL STATE ===
CURRENT_SCREEN=""
declare -A SCREENS=()
# example: 
# SCREENS["main_menu"]="screen_main_menu"
# screen_main_menu() { ... }

SCREEN_HISTORY=()
SHOULD_EXIT=false
DIRTY=true
# === INTERNAL STATE ===


# === BASIC FUNCTIONS ===
init_terminal() {
	shopt -s checkwinsize
	(:)
	printf "%s%s%s" "${ALT_SCREEN_ENTER}" "${CURSOR_HIDE}" "${WRAP_OFF}"
	trap "at_exit; cleanup" EXIT
	trap 'exit 130' INT
	trap 'exit 143' TERM
	trap 'exit 129' HUP
	DIRTY=true
}

cleanup() {
	printf "%s%s%s%s" "${RESET}" "${WRAP_ON}" "${CURSOR_SHOW}" "${ALT_SCREEN_EXIT}"
}

at_exit() {
	:
}

clear_screen() {
	printf "%s%s%s" "${RESET}" "${SCREEN_CLEAR}" "${CURSOR_HOME}"
}

cursor_pos() {
	local line
	printf '\e[6n' > /dev/tty
	while true; do
		IFS= read -r -u 3 line
		case "$line" in
			POS:*)
				printf "%s" "${line#POS:}"
				return ;;
		esac
	done
}

move_cursor() {
	printf "%s[%d;%dH" "${ESC}" "${1:-1}" "${2:-1}"
}
# === BASIC FUNCTIONS ===


# === NAVIGATION ===
push_screen() {
	[[ -n ${SCREENS["$1"]+x} ]] || return 1

	SCREEN_HISTORY+=("$CURRENT_SCREEN")
	CURRENT_SCREEN="$1"
	DIRTY=true
}

pop_screen() {
	if (( ${#SCREEN_HISTORY[@]} > 0 )); then
		CURRENT_SCREEN=${SCREEN_HISTORY[-1]}
		unset 'SCREEN_HISTORY[-1]'
		DIRTY=true
	else
		SHOULD_EXIT=true
	fi
}

goto_screen() {
	[[ -n ${SCREENS["$1"]+x} ]] || return 1
	
	CURRENT_SCREEN="$1"
	DIRTY=true
}
# === NAVIGATION ===


# === DRAWING ===
drawing_begin() { printf '\e[?2026h'; }
drawing_end()   { printf '\e[?2026l'; }



declare -A WIDTH_CACHE=()
STR_WIDTH=""
wcswidth() {
	local s=$1 pos col

	[[ -z $s ]] && { STR_WIDTH=0; return 0; }

	if [[ -n ${WIDTH_CACHE["$s"]+x} ]]; then
		STR_WIDTH=${WIDTH_CACHE["$s"]}
		return 0
	fi

	printf "%s%s" "$CURSOR_SAVE" "$CURSOR_HOME"
	printf '%s' "$s"
	pos=$(cursor_pos)
	printf "%S" "$CURSOR_RESTORE"

	col=${pos#*;}
	STR_WIDTH=$(( col - 1 ))
	WIDTH_CACHE["$s"]=$STR_WIDTH
	return 1
}

draw_box() {
	local row=$1 col=$2 w=$3 h=$4
	local i line

	# Верхняя грань
	printf -v line '%*s' "$(( w - 2 ))" ''
	printf '\e[%d;%dH┌%s┐' "$row" "$col" "${line// /─}"

	# Боковые грани
	printf -v line '%*s' "$(( w - 2 ))" ''
	for (( i = 1; i < h - 1; i++ )); do
		printf '\e[%d;%dH│%s│' "$(( row + i ))" "$col" "$line"
	done

	# Нижняя грань
	printf -v line '%*s' "$(( w - 2 ))" ''
	printf '\e[%d;%dH└%s┘' "$(( row + h - 1 ))" "$col" "${line// /─}"
}
# === DRAWING ===
