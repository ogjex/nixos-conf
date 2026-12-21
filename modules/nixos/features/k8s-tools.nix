# Kubernetes client tooling + local clusters (workstations).
{
  flake.modules.nixos.k8s-tools =
    { pkgs, ... }:
    {
      virtualisation.cri-o.enable = true;
      environment.systemPackages = with pkgs; [
        kubectl
        kubernetes
        kubernetes-helm
        fluxcd
        fluxcd-operator
        kustomize
        istioctl
        talosctl
        cri-tools
        kind
        minikube
        k9s
      ];
    };
}
