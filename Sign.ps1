param([switch]$Init,[string]$Key,[string]$Payload)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Security
if(!$Key){throw 'Specify -Key outside your repository and keep a safe backup of the signing key.'}
$path=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Key)
if($path.StartsWith($PSScriptRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Key must be outside the source tree.'}
$pub=Join-Path $PSScriptRoot 'public.pem'
if($Init){
 if(Test-Path -LiteralPath $path){throw 'Key exists'}
 if(Test-Path -LiteralPath $pub){throw 'Use a fresh directory for your own fork and public key.'}
 $der=& node -e "let k=require('node:crypto').generateKeyPairSync('ed25519');require('node:fs').writeFileSync(process.argv[1],k.publicKey.export({format:'pem',type:'spki'}));console.log(k.privateKey.export({format:'der',type:'pkcs8'}).toString('base64'))" $pub
 if($LASTEXITCODE -ne 0){throw 'Key generation failed'}
 $enc=[Security.Cryptography.ProtectedData]::Protect([Convert]::FromBase64String($der),$null,[Security.Cryptography.DataProtectionScope]::CurrentUser)
 [IO.File]::WriteAllBytes($path,$enc)
}else{
 $secret=[Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($path),$null,[Security.Cryptography.DataProtectionScope]::CurrentUser)
 [Convert]::ToBase64String($secret) | node (Join-Path $PSScriptRoot 'sign.cjs') $Payload
 if($LASTEXITCODE -ne 0){throw 'Signing failed'}
}

