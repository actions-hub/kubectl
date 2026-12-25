#!/bin/sh

set -e

if [ "$#" -eq 1 ]; then
    # Split legacy single-string commands without expanding wildcards.
    set -f
    # shellcheck disable=SC2086
    set -- $1
fi

configure() (
    mkdir -p "$HOME/.kube"
    config=$(mktemp "$HOME/.kube/config.XXXXXX")
    trap 'rm -f "$config"' EXIT
    export KUBECONFIG="$config"

    if [ -n "$KUBE_CONFIG" ]; then
        printf '%s' "$KUBE_CONFIG" | base64 -d > "$config"
        if [ ! -s "$config" ]; then
            echo "KUBE_CONFIG is empty after decoding." >&2
            exit 1
        fi

        kubectl config view > /dev/null
        if [ -n "$KUBE_CONTEXT" ]; then
            kubectl config use-context "$KUBE_CONTEXT"
        fi
    else
        if [ -z "$KUBE_TOKEN" ] && { [ -z "$KUBE_USERNAME" ] || [ -z "$KUBE_PASSWORD" ]; }; then
            echo "No credentials found. Please provide KUBE_TOKEN, or KUBE_USERNAME and KUBE_PASSWORD. Exiting..." >&2
            exit 1
        fi

        printf '%s' "$KUBE_CERTIFICATE" | base64 -d > "$HOME/.kube/certificate"
        kubectl config set-cluster default --server="https://$KUBE_HOST" --certificate-authority="$HOME/.kube/certificate" > /dev/null

        if [ -n "$KUBE_USERNAME" ] && [ -n "$KUBE_PASSWORD" ]; then
            kubectl config set-credentials cluster-admin --username="$KUBE_USERNAME" --password="$KUBE_PASSWORD" > /dev/null
        else
            kubectl config set-credentials cluster-admin --token="$KUBE_TOKEN" > /dev/null
        fi

        kubectl config set-context default --cluster=default --namespace=default --user=cluster-admin > /dev/null
        kubectl config use-context default > /dev/null
    fi

    mv "$config" "$HOME/.kube/config"
)

if [ ! -f "$HOME/.kube/config" ]; then
    if [ -n "$KUBE_CONFIG" ] || [ -n "$KUBE_HOST" ]; then
        configure
    elif [ "$1" != "kustomize" ]; then
        echo "No authorization data found. Please provide KUBE_CONFIG or KUBE_HOST variables. Exiting..." >&2
        exit 1
    fi
fi

if [ -z "$dest" ]; then
    exec kubectl "$@"
fi

case "$dest" in
    *[[:cntrl:]]*|*'='*|*'<<'*)
        echo "Invalid redirect-to variable name." >&2
        exit 1
        ;;
esac

: "${GITHUB_ENV:?redirect-to requires GITHUB_ENV}"
output=$(mktemp)
trap 'rm -f "$output"' EXIT
kubectl "$@" > "$output"

awk 'NF { gsub(/%/, "%25"); gsub(/\r/, "%0D"); print "::add-mask::" $0 }' "$output"
delimiter=$(openssl rand -hex 16)
{
    printf '%s<<%s\n' "$dest" "$delimiter"
    awk '{ print }' "$output"
    printf '%s\n' "$delimiter"
} >> "$GITHUB_ENV"
