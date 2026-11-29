$env:MSYS_NO_PATHCONV = "1"
$env:MSYS2_ARG_CONV_EXCL = "*"

$openssl = "C:\Program Files\Git\usr\bin\openssl.exe"
$dir = Join-Path $PSScriptRoot "users"
New-Item -ItemType Directory -Force -Path $dir | Out-Null

$users = @(
    @{ Name = "test-security-auditor";       Group = "k8s-security" },
    @{ Name = "test-secret-manager";         Group = "k8s-dev-secret-managers" },
    @{ Name = "test-cluster-viewer";         Group = "k8s-viewers" },
    @{ Name = "test-namespace-configurator"; Group = "k8s-configurators" }
)

foreach ($user in $users) {
    $name = $user.Name
    $group = $user.Group
    $key = Join-Path $dir "$name.key"
    $csr = Join-Path $dir "$name.csr"
    $crt = Join-Path $dir "$name.crt"
    $yaml = Join-Path $dir "$name.yaml"

    & $openssl genrsa -out $key 2048
    & $openssl req -new -key $key -out $csr -subj "/CN=$name/O=$group"

    $request = [Convert]::ToBase64String([IO.File]::ReadAllBytes($csr))
    [IO.File]::WriteAllText($yaml, @"
apiVersion: certificates.k8s.io/v1
kind: CertificateSigningRequest
metadata:
  name: $name
spec:
  signerName: kubernetes.io/kube-apiserver-client
  expirationSeconds: 31536000
  usages:
    - client auth
  request: $request
"@)

    kubectl delete csr $name --ignore-not-found
    kubectl apply -f $yaml
    kubectl certificate approve $name

    $cert = kubectl get csr $name -o jsonpath="{.status.certificate}"
    [IO.File]::WriteAllBytes($crt, [Convert]::FromBase64String($cert))

    kubectl config set-credentials $name --client-certificate=$crt --client-key=$key --embed-certs=true
    kubectl config set-context $name --cluster=minikube --user=$name
}
