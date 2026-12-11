# 0009: Plex runs in the cluster, unpinned and without host networking

## Status

Accepted

## Context

Plex was the last service on its own VM (Vera) on the same Proxmox host (Ivy) as the cluster nodes. Moving it frees Vera for other use (#77). The bar is "no worse than today": Plex gains nothing from Kubernetes itself.

The obvious shape is a node-pinned pod with `hostNetwork: true`, which keeps LAN discovery (GDM) and the real client IP. We rejected it because no service in this cluster is pinned to a node, and a pin would put a 6-core transcode burst on a fixed node.

## Decision

Plex runs as a single Recreate Deployment with no node pinning or affinity (kube1 is excluded already by its control-plane taint). The config lives on a Longhorn RWO volume (SQLite does not work on NFS), media is the existing NFS mount from `fern`, read-only, and the transcode directory is a disk-backed `emptyDir`.

External access stays a direct router port forward of 32400 to a MetalLB `LoadBalancer` with `externalTrafficPolicy: Local`, so Plex sees real client IPs and still tells LAN from remote. Traefik and tunnels are out: Plex's terms restrict proxying media streams.

Resources: CPU request 2 and limit 6 (so a transcode cannot take a whole 8-core node), memory request 1Gi and limit 6Gi.

## Consequences

- No GDM auto-discovery on the LAN. Clients signed in to plex.tv still find the server, and DLNA is not used.
- A node failure means a few minutes of downtime while the pod reschedules and the volume reattaches. Accepted.
- Under `Local` the service IP moves with the pod, with a short ARP gap on reschedule.
- Ivy is CPU-oversubscribed already and RAM is nearly fully committed, so the limits are not a guarantee and the migration does not change host totals. Shrinking Vera is the only way to free RAM.
- Plex has no PodDisruptionBudget or spreading: it lands wherever the scheduler puts it.
- Cutover is a single copy with Vera's Plex stopped. Vera's config stays untouched for about a week, and rollback is restarting it and moving the port forward back.
