# kubernetes-v2

## Argo CD

Install / upgrade Argo CD and apply the self-managed `Application` (run from anywhere). Set `CLUSTER_ENV` to match the cluster (`dev` default, `prod` for production):

```bash
export KUBECONFIG=path/to/kubeconfig
CLUSTER_ENV=prod ./kubernetes-v2/bootstrap.sh
```

**UI:** open `https://localhost:8080` after:

```bash
kubectl port-forward -n argocd svc/argocd-server 8080:443
```

**Initial admin password:** printed at the end of `bootstrap.sh` when `argocd-initial-admin-secret` still exists (first install).

## Vault AppRole secret (SealedSecret)

Used for `vault-approle-eso` in the `external-secrets` namespace. Plain `kubectl create secret` is only a one-off.

1. **Find the controller Service**:

   ```bash
   kubectl get svc -n sealed-secrets
   ```

2. **Seal the secret** (replace `NAME` with the Service name from step 2, and the literals with your role ID and secret ID):

   ```bash
   kubectl create secret generic vault-approle-eso -n external-secrets \
     --from-literal=role-id='YOUR_ROLE_ID' \
     --from-literal=secret-id='YOUR_SECRET_ID' \
     --dry-run=client -o yaml \
   | kubeseal --format yaml \
       --controller-namespace sealed-secrets \
       --controller-name NAME \
       -o yaml
   ```

3. **Put only `spec.encryptedData` in git** under `kubernetes-v2/values/dev/external-secrets/values.yaml`:
   - `homelab.vaultAppRoleSealedSecret.enabled: true`
   - `homelab.vaultAppRoleSealedSecret.encryptedData.role-id` and `.secret-id` — copy the two ciphertext lines from the `kubeseal` output.

## Removing an app

Deleting `values/prod/<app>/` removes the app's workloads but not its data. PVCs, the hand-written NFS PersistentVolumes and chart-managed Namespaces carry `argocd.argoproj.io/sync-options: Prune=false,Delete=false`, and Argo CD never deletes the namespaces it creates through `CreateNamespace=true`. PVCs created by a StatefulSet (Loki, Prometheus, Alertmanager) are kept too.

Adding the folder back under the same name reuses the PVCs and PVs, as long as neither was deleted in between. Renaming the folder creates a new namespace: Longhorn volumes start empty and the old data stays in the old namespace, while NFS apps point at the same share and see the same files. Pi-hole's PV name is fixed, so delete its old PVC and PV before renaming it.

### Deleting the data on purpose

This is a manual step, and deleting a Longhorn PVC deletes its volume straight away.

1. Delete `values/prod/<app>/`, merge, and wait for the app's pods to stop.
2. If you might need the data again, check in the Longhorn UI that the volume has a recent backup.
3. List the PVCs and note the `VOLUME` of any NFS ones, then delete the PVCs you no longer need:

   ```bash
   kubectl get pvc -n <app>
   kubectl delete pvc -n <app> <pvc>
   ```

4. For each NFS PVC you deleted, delete its PV, which is now `Released`. Do this after the PVC, because a bound PV hangs in `Terminating`. A `Released` PV can't be bound again, so leaving it behind blocks adding the app back. The files on the NFS share are not touched. Longhorn PVs are removed with their PVC.

   ```bash
   kubectl get pv
   kubectl delete pv <pv>
   ```

5. Once nothing in the namespace is needed, delete it. This also deletes any PVC still in it, so repeat step 4 for any NFS PV that leaves `Released`:

   ```bash
   kubectl delete namespace <app>
   ```

6. Delete what is stored outside the cluster, if it is no longer needed: the app's directory on the NFS share, and the volume's backups in the Longhorn UI.

If a chart drops a PVC or PV while the app stays, the app shows `OutOfSync` until they are deleted as in steps 3 and 4.
