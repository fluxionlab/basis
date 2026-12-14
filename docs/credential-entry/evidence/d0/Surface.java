package lab.fluxion.basis;
import androidx.credentials.*;
import androidx.credentials.exceptions.GetCredentialException;
class Surface {
    void surface(EditorColumn.Field f, String json, android.os.CancellationSignal signal, CredentialManagerCallback<GetCredentialResponse,GetCredentialException> c, PublicKeyCredential assertion) {
        f.setAutofillHints("smsOTPCode");
        CredentialManager.create(f.getContext()).getCredentialAsync(f.getContext(), new GetCredentialRequest.Builder().addCredentialOption(new GetPublicKeyCredentialOption(json)).build(), signal, f.getContext().getMainExecutor(), c);
        signal.cancel();
        assertion.getAuthenticationResponseJson();
    }
}
