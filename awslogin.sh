#!/usr/bin/env bash
# Sign in to AWS through Okta for one environment and refresh that AWS CLI profile.
# Usage: awslogin.sh [OPTIONS] [ENVIRONMENT]   (no environment: choose from a menu)
#   --role ROLE      sign in with this role (a name such as FSS19-Deployers, or a full ARN)
#   --choose-role    show the role menu, even if a role is saved for the environment
#   --remember       make the role you sign in with the default for the environment
#   --forget-role    clear the saved role, so each sign-in shows the role menu
#   --profile NAME   save the session in AWS CLI profile NAME (default: the environment name),
#                    so you can keep sessions for two roles at the same time
set -euo pipefail
# shellcheck source=lib/common.sh
source "$(dirname "$(readlink -f "$0")")/lib/common.sh"
require_tools saml2aws aws

usage() { sed -n '3,10 s/^# \{0,1\}//p' "$0" >&2; exit "${1:-0}"; }

env= role=${LOGIN_ROLE} choose= remember= forget=
while (($#)); do
  case $1 in
    --role) [[ -n ${2:-} ]] || usage 1; role=$2; shift ;;
    --role=*) role=${1#*=} ;;
    --choose-role) choose=1 ;;
    --remember) remember=1 ;;
    --forget-role) forget=1 ;;
    --profile) [[ -n ${2:-} ]] || usage 1; LOGIN_PROFILE=$2; shift ;;
    --profile=*) LOGIN_PROFILE=${1#*=} ;;
    -h|--help) usage ;;
    -*) say "Unknown option: $1"; usage 1 ;;
    *) [[ -z $env ]] || usage 1; env=$1 ;;
  esac
  shift
done
[[ -n $role && -n $choose ]] && die "Use --role or --choose-role, not both."

env=$(choose_env "$env")
ensure_env "$env"

if [[ -n $forget ]]; then
  remember_role "$env" ""
  say "Cleared the saved role for $env. The next sign-in shows the role menu."
fi
if [[ -n $role ]]; then
  LOGIN_ROLE=$(resolve_role "$env" "$role")
  [[ -n $LOGIN_ROLE ]] || die "Give the full role ARN (arn:aws:iam::ACCOUNT:role/$role); the $env account is not known yet."
fi
[[ -n $choose ]] && without_saved_role "$env"

login "$env"

profile=$(login_profile "$env")
arn=$(aws sts get-caller-identity --profile "$profile" --region "$REGION" --no-cli-pager --query Arn --output text)
expires=$(aws configure get x_security_token_expires --profile "$profile" 2>/dev/null || true)
if [[ -n $remember ]]; then
  SAML_CONFIG=${SAML_CONFIG_REAL:-$SAML_CONFIG} remember_role "$env" "$(role_of_session "$profile")"
  say "Saved this role as the default for $env."
fi
role_name=${arn#*:assumed-role/}
say ""
say "Signed in to $env as ${role_name%%/*} (${arn##*/})."
[[ -n $expires ]] && say "Valid until $expires."
say "Use it with:  aws --profile $profile ...   or   export AWS_PROFILE=$profile"
