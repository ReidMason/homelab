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

Deleting `values/prod/<app>/` removes the app's workloads but not its data. PVCs and chart-managed Namespaces carry `argocd.argoproj.io/sync-options: Prune=false,Delete=false`, and Argo CD never deletes the namespaces it creates through `CreateNamespace=true`. Adding the folder back under the same name reuses the PVCs. Renaming it creates a new namespace with new, empty volumes; the old data stays in the old namespace.

Exceptions:

- **Loki:** its PVC comes from a StatefulSet that deletes it when the app is removed, so its Longhorn volume is lost.
- **Apps with an NFS PersistentVolume:** the Application stays in `Deleting` until the PVC is deleted, because the PV is still bound to it. The files on the NFS share are not touched.

### Deleting the data on purpose

This is a manual step, and deleting a Longhorn PVC deletes its volume straight away.

1. Delete `values/prod/<app>/`, merge, and wait for the app's pods to stop.
2. If you might need the data again, check in the Longhorn UI that the volume has a recent backup.
3. List the PVCs, then delete the ones you no longer need:

   ```bash
   kubectl get pvc -n <app>
   kubectl delete pvc -n <app> <pvc>
   ```

4. Once nothing in the namespace is needed, delete it. This also deletes any PVC still in it:

   ```bash
   kubectl delete namespace <app>
   ```

5. Delete what is stored outside the cluster, if it is no longer needed: the app's directory on the NFS share, and the volume's backups in the Longhorn UI.

If a chart drops a PVC while the app stays, the app shows `OutOfSync` until that PVC is deleted as in step 3.
