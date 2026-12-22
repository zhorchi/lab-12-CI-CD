# In WSL, keep a configured Linux client or use the Windows kind context.
if [[ -n ${WSL_DISTRO_NAME:-} && -z ${KUBECONFIG:-} ]] &&
   ! kubectl config current-context >/dev/null 2>&1 &&
   command -v kubectl.exe >/dev/null; then
  kubectl() { kubectl.exe --context=kind-lab12 "$@"; }
fi
