#
# ~/.bash_aliases
#

# shellcheck shell=bash disable=SC1090,SC2139,SC1091

if [[ "$OS" == "macos" ]]; then
    export TRASH="${HOME}/.Trash"
else
    export TRASH="${HOME}/.local/share/Trash/files"
fi

# rm wrapper to move file(s) to trash folder instead of deleting them
function trash {
    if [[ "${TRASH}" == "" ]]; then
        echo "No trash folder found."
        return 1
    fi

    local flags=()
    for arg in "$@"; do
        if [[ "${arg}" == -* ]]; then
            # drop -r/-R/--recursive arguments
            if [[ "${arg}" == "--recursive" ]]; then
                continue
            elif [[ "${arg}" != --* ]]; then
                arg="${arg//[rR]/}"
                [[ "${arg}" == "-" ]] && continue
            fi
            flags=("${flags[@]}" "${arg}")
            continue
        fi

        # move file to trash folder, or delete /tmp/* files
        if [[ "${arg}" == "/tmp/"* ]]; then
            #echo "rm -r ${arg%/}"
            env rm -r "${arg%/}"
        else
            #echo "mv ${flags[@]} -v --backup=numbered ${arg%/} ${TRASH}"
            env mv "${flags[@]}" -v --backup=numbered "${arg%/}" "${TRASH}"
        fi
    done
}

function play_trash_sound {
    if [[ "$OS" == "macos" ]]; then
        touch "${TRASH}"/.delete_me && osascript -e 'tell app "Finder" to empty' \;
    fi
}

function empty_trash {
    if [[ "${TRASH}" == "" ]]; then
        echo "No trash folder found."
        return 1
    elif [[ -n "$(env find "${TRASH}" -maxdepth 0 -type d -empty)" ]]; then
        echo "Trash is already empty."
        return 1
    fi

    read -p "Are you sure you want to permamently erase the items in the trash? [y/N] " -r
    if [[ ${REPLY} =~ ^[Yy]$ ]]; then
        for file in "${TRASH}"/{..?,.[!.],}*; do
            if [[ -e "${file}" ]] || [[ -L "${file}" ]]; then
                env rm -rf --preserve-root "${file}" && echo "deleted '${file}'"
            fi
        done && (play_trash_sound &) 2> /dev/null
    fi
}

function touch_url_file {
    local filename="${1:-file}"
    echo -e "[InternetShortcut]\nURL=$2" > "${filename%.url}.url"
}

function benchmark_prompt {
    time (
        [[ -n "$PROMPT_COMMAND" ]] && eval "$PROMPT_COMMAND"
        _prompt="${PS1@P}"
    )
}

function port-info {
    sudo lsof -i -n | grep "${1:-""}"
}

if command -v "pv" &> /dev/null; then
    function compress-subdirs {
        local dir
        for dir in "${1:-.}"/*/; do
            dir="${dir%/}"
            # -T0 uses every core. Level 10 is a reasonable middle setting.
            # Use -19 for smaller files that take much longer, or -3 for faster runs.
            echo "$dir"
            tar -C "$dir" -cf - . \
                | pv -s "$(du -sb "$dir" | cut -f1)" \
                | zstd -T0 -10 -q -o "$dir.tar.zst" || return
        done
    }
fi

function magit {
    (cd "${1:-.}" \
        && emacs --eval "(progn (require 'magit)
                                (magit-status (or (magit-toplevel) default-directory)))")
}

# route the robot LAN around eduVPN, which tunnels the whole Wi-Fi subnet
function lan-bypass {
    local routes="10.237.20.0/25 0.0.0.0 10, 10.237.20.128/25 0.0.0.0 10"
    case "$1" in
        on) nmcli con modify VLAN20 +ipv4.routes "$routes" ;;
        off) nmcli con modify VLAN20 -ipv4.routes "$routes" ;;
        *)
            nmcli -g ipv4.routes con show VLAN20
            return
            ;;
    esac
    nmcli device reapply wlp1s0
}

# keep colors through pipes in a terminal, but print none without one (e.g. Org Babel blocks)
if [[ -t 1 ]]; then
    color_when="always"
    tree_color_flag="-C"
else
    color_when="never"
    tree_color_flag="-n"
fi

alias rm=trash     # trash files instead of deleting
alias mv="mv -iv"  # confirmatory, verbose
alias cp="cp -ivr" # confirmatory, verbose, recursive
alias ln="ln -iv"  # confirmatory, verbose
alias ls="ls -vh --color=${color_when} \
    --group-directories-first"    # human-readable, version-ordered, colored, dirs first
alias ll="ls -l"                  # ll := list
alias la="ls -la"                 # la := list all
alias mkdir="mkdir -pv"           # recursive, verbose
alias chmod="chmod -v"            # verbose
alias chown="chown -v"            # verbose
alias ec="emacsclient -a '' -c &" # start emacs daemon and/or client
if command -v "git" &> /dev/null; then
    alias gS="git switch"
    alias gf="git fetch"
    alias gs="git status"
    alias gd="git diff"
    alias ga="git add"
    alias gc="git commit"
    alias gp="git push"
    alias gP="git pull"
    alias gz="git stash"
    alias gl="git log --graph --all --format='%C(auto)%h%d %s %C(dim)%an, %ar%C(reset)'"
    alias gll="git log --graph --all --pretty=short"
    if __load_completion git 2> /dev/null; then
        __git_complete gS _git_switch
        __git_complete gf _git_fetch
        __git_complete gs _git_status
        __git_complete gd _git_diff
        __git_complete ga _git_add
        __git_complete gc _git_commit
        __git_complete gp _git_push
        __git_complete gP _git_pull
        __git_complete gz _git_stash
        __git_complete gl _git_log
        __git_complete gll _git_log
    fi
    function gsync {
        git stash \
            && git pull --recurse-submodules=off \
            && git stash apply \
            && git add . \
            && git commit -m "${1:-"Update locally"}" \
            && git push \
            && git stash clear
    }
fi
if command -v "docker" &> /dev/null; then
    function devcontainer-shell {
        local last_file="${XDG_STATE_HOME:-${HOME}/.local/state}/devcontainer-shell-last"
        local devcontainer_name="${1:-$(cat "$last_file" 2> /dev/null)}"
        devcontainer_name="${devcontainer_name:-$(docker ps --format '{{.Names}}' | head -n1)}"
        echo "$devcontainer_name" | tee "$last_file"
        docker exec \
            -w /workspace \
            -it "$devcontainer_name" \
            env TERM=xterm-256color \
            bash -l
    }
    alias ds=devcontainer-shell
fi
alias tree="tree \
    -FN ${tree_color_flag} -L 2 \
    --dirsfirst \
    -I '.DS_Store|.localized|._*' --matchdirs"
alias ports="lsof -i -P -n | env grep LISTEN" # see what is listening on which ports
alias sftp='$(which with-readline 2> /dev/null) sftp'
alias vimrc="vim ~/.vim/vimrc"
alias wi="vim +WikiIndex"
alias dunnet="clear && emacs -batch -l dunnet 1> /dev/null"
alias py="python3"
alias ipy="ipython"
alias pyclean="find . -type f -name '*.py[co]' -delete -o -type d -name __pycache__ -delete"

if command -v "vint" &> /dev/null; then
    function lint-vim {
        if [[ -f "$1" ]]; then
            vint "$1"
        else
            find "${1:-"."}" -path '*/pack' -prune -o -regex "\(.*\.vim\|.*vimrc\)" -print0 | xargs -0 -n 1 vint
        fi
    }
fi

if ! command -v "open" &> /dev/null; then
    alias open=xdg-open
fi

if command -v "rg" &> /dev/null; then
    alias grep="rg --color=${color_when} --heading --line-number -uu \
        -g '!.git' -g '!.venv' -g '!.conda' -g '!.pixi' -g '!pack'"
else
    alias grep='env grep --color -I -H -E -n -r --exclude-dir={.git,.venv,.conda,.pixi,pack}'
fi

unset color_when tree_color_flag

if command -v "fdfind" &> /dev/null; then
    alias fd="fdfind"
fi

if command -v "fd" &> /dev/null; then
    alias find="fd -E .git -E .venv -E .conda -E .pixi -E pack"
else
    function find {
        local p=() x=(\( -name .git -o -name .venv -o -name .conda -o -name .pixi -o -name pack \) -prune -o)
        while [[ $1 && ! $1 =~ ^[-!\(] ]]; do
            p+=("$1")
            shift
        done
        if [[ $# -eq 0 ]]; then
            set -- -print
        elif [[ $* =~ -(print|exec|ok|delete|ls) ]]; then
            set -- \( "$@" \)
        else
            set -- \( "$@" \) -print
        fi
        command find "${p[@]:-.}" "${x[@]}" "$@"
    }
fi

if command -v "sshfs" &> /dev/null; then
    function tudelft_mount {
        local mount_point="$XDG_RUNTIME_DIR/tudelft"
        if ! timeout 2 bash -c '</dev/tcp/sftp.tudelft.nl/22' 2> /dev/null; then
            echo "sftp.tudelft.nl unreachable: connect to TU Delft's network or VPN" >&2
            return 1
        fi
        fusermount3 -uzq "$mount_point"
        mkdir -p "$mount_point" || return
        if ! sshfs -o reconnect tudelft-sftp: "$mount_point"; then
            rmdir "$mount_point" 2> /dev/null
            return 1
        fi
        ln -sfn "$mount_point" ~/tudelft
    }
fi

if command -v "glab" &> /dev/null; then
    function mrs {
        # shellcheck disable=SC2016
        glab todo list --type MergeRequest -F json "$@" --jq '
            def trunc: if length > 60 then .[:57] + "..." else . end;
            def action_order: ["review_requested", "review_submitted", "approval_required",
                "directly_addressed", "mentioned", "assigned", "build_failed", "unmergeable"];
            (["Project", "Nr.", "Title", "Action", "Created"] | @tsv),
            (sort_by(.action_name as $action | action_order | index($action) // length)
                | .[] | [(.project.path_with_namespace | split("/") | last | trunc),
                    .target.iid,
                    (.target.title | trunc),
                    .action_name,
                    (.created_at | sub("\\.[0-9]+"; "") | sub(":(?<m>[0-9]{2})$"; .m)
                        | strptime("%Y-%m-%dT%H:%M:%S%z") | mktime
                        | (now - .) / 3600 | floor | "\(.) hours ago")
                    ] | @tsv)' | column -t -s $'\t'
    }
fi

if [[ "$OS" == "macos" ]]; then
    alias update="brew update && brew upgrade -y && brew autoremove && brew cleanup --prune=all"
    function dsclean {
        env find "$(realpath "${1:-${HOME}}")" \
            \( -path "${HOME}/Library" -o -path /System -o -path /Volumes -o -path /private -o -path /dev \) -prune \
            -o -type f -name .DS_Store -exec rm -fv {} +
    }
else
    alias update="sudo apt update && sudo apt upgrade -y && sudo apt autoremove -y"
fi

if command -v "opencode" &> /dev/null; then
    alias oc="opencode"
fi

# lazy Conda
if [[ -f ~/.conda/conda_init.sh ]]; then
    # lazy conda initialization
    function conda {
        # TIME ~500ms
        unset "${FUNCNAME[0]}"
        echo -ne "-- Initializing conda ..."
        # export CONDA_BASH_COMPLETION_LOADED="Y"
        source ~/.conda/conda_init.sh
        echo -e " DONE"
        "${FUNCNAME[0]}" "$@"
    }

    if command -v "mamba" &> /dev/null; then
        conda_mamba="mamba"
    else
        conda_mamba="conda"
    fi

    alias env_dump="${conda_mamba} env export | cut -f 1 -d '=' | /usr/bin/env grep -v '^prefix: ' >"
    alias sb="${conda_mamba} activate sandbox &> /dev/null"

    unset conda_mamba
fi

# Catkin (ROS 1)
if command -v "catkin" &> /dev/null; then
    function cdws {
        if catkin locate --workspace "$(realpath "$1")" &> /dev/null; then
            cd "$1" && source "$(catkin locate --devel)"/setup.bash
        else
            echo "Not a Catkin workspace: $(realpath --quiet "$1")"
            return 1
        fi
    }

    # merge all build/*/copmile_commands.json to a single build/copmile_commands.json
    function merge_compile_commands {
        local build_dir="$(catkin locate --build)"
        jq -s 'map(.[])' "${build_dir}"/*/compile_commands.json > "${build_dir}"/compile_commands.json
    }
fi

# Colcon (ROS 2)
if command -v "colcon" &> /dev/null; then
    alias cb="colcon build --symlink-install"
    alias cbp="colcon build --symlink-install --packages-select"
    alias ws="source install/setup.bash"
fi

# Control BLE light bulb
if command -v "ble_write" &> /dev/null; then
    alias ble_lamp='ble_write -n "MIPOW SMART BULB" -u "0000fffc-0000-1000-8000-00805f9b34fb" -v'
fi
