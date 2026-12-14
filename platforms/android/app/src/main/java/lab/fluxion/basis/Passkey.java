package lab.fluxion.basis;

import android.os.CancellationSignal;
import android.os.Looper;
import android.util.Base64;
import androidx.credentials.CredentialManagerCallback;
import androidx.credentials.GetCredentialRequest;
import androidx.credentials.GetCredentialResponse;
import androidx.credentials.GetPublicKeyCredentialOption;
import androidx.credentials.PublicKeyCredential;
import androidx.credentials.exceptions.GetCredentialCancellationException;
import androidx.credentials.exceptions.GetCredentialException;
import androidx.credentials.exceptions.GetCredentialProviderConfigurationException;
import androidx.credentials.exceptions.GetCredentialUnsupportedException;
import androidx.credentials.exceptions.NoCredentialException;
import java.lang.ref.WeakReference;
import java.util.UUID;
import java.util.function.BiConsumer;
import java.util.function.Consumer;
import org.json.JSONException;
import org.json.JSONObject;

/** A single sign-in attempt owned by one mounted editor. */
public final class Passkey {
    public enum Result { SUCCESS, CANCELLED, UNAVAILABLE, ERROR }

    /**
     * All calls and replies run on the UI thread. Scope the exchange to
     * request, reply with null on failure, and release transport on cancel.
     */
    public interface Service {
        /** Local configuration only. Check association, signing and account readiness. */
        boolean available(String domain, String application);
        void begin(UUID request, BiConsumer<String, byte[]> reply);
        void verify(UUID request, String assertionJson, Consumer<Boolean> reply);
        void cancel(UUID request);
    }

    private static final int IDLE = 0, CHALLENGE = 1, PICKER = 2, VERIFICATION = 3;
    private final WeakReference<CounterActivity.Host> owner;
    private final UUID request = UUID.randomUUID();
    private final String domain;
    private Service service;
    private Consumer<Result> completion;
    private CancellationSignal picker;
    private int phase = CHALLENGE;

    static void mainThread() {
        if (Looper.myLooper() != Looper.getMainLooper())
            throw new IllegalStateException("Passkey login requires the UI thread");
    }

    Passkey(CounterActivity.Host host, String domain, Service service, Consumer<Result> completion) {
        owner = new WeakReference<>(host);
        this.domain = domain;
        this.service = service;
        this.completion = completion;
    }

    void start() {
        WeakReference<Passkey> target = new WeakReference<>(this);
        service.begin(request, (rp, challenge) -> {
            Passkey attempt = target.get();
            if (attempt != null) attempt.challenge(rp, challenge);
        });
    }

    private void challenge(String rp, byte[] bytes) {
        mainThread();
        if (phase != CHALLENGE) return;
        if (!domain.equals(rp) || bytes == null || bytes.length == 0) {
            finish(Result.ERROR);
            return;
        }
        CounterActivity.Host host = owner.get();
        if (host == null || !host.screen.isAttachedToWindow()) {
            finish(Result.UNAVAILABLE);
            return;
        }
        phase = PICKER;
        picker = new CancellationSignal();
        String challenge = Base64.encodeToString(bytes, Base64.NO_PADDING | Base64.NO_WRAP | Base64.URL_SAFE);
        try {
            String json = new JSONObject().put("rpId", domain).put("challenge", challenge).toString();
            GetCredentialRequest options = new GetCredentialRequest.Builder()
                    .addCredentialOption(new GetPublicKeyCredentialOption(json)).build();
            host.showPasskey(options, picker, new Receiver(this));
        } catch (JSONException | IllegalArgumentException | IllegalStateException | SecurityException e) {
            if (phase != PICKER) throw new IllegalStateException("Passkey callback failed", e);
            finish(Result.ERROR);
        }
    }

    // A late SDK callback must not keep an attempt, activity or view alive.
    private static final class Receiver implements CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
        private final WeakReference<Passkey> target;
        Receiver(Passkey attempt) { target = new WeakReference<>(attempt); }

        @Override public void onResult(GetCredentialResponse response) {
            mainThread();
            Passkey attempt = target.get();
            if (attempt != null && attempt.phase == PICKER) attempt.assertion(response);
        }

        @Override public void onError(GetCredentialException error) {
            mainThread();
            Passkey attempt = target.get();
            if (attempt == null || attempt.phase != PICKER) return;
            if (error instanceof GetCredentialCancellationException) attempt.finish(Result.CANCELLED);
            else if (error instanceof NoCredentialException || error instanceof GetCredentialUnsupportedException
                    || error instanceof GetCredentialProviderConfigurationException) attempt.finish(Result.UNAVAILABLE);
            else attempt.finish(Result.ERROR);
        }
    }

    private static boolean valid(String assertion) {
        try {
            JSONObject credential = new JSONObject(assertion);
            JSONObject response = credential.getJSONObject("response");
            return "public-key".equals(credential.opt("type")) && present(credential, "id")
                    && present(response, "clientDataJSON") && present(response, "authenticatorData")
                    && present(response, "signature");
        } catch (JSONException e) {
            return false;
        }
    }

    private static boolean present(JSONObject object, String key) {
        return object.opt(key) instanceof String value && !value.isEmpty();
    }

    private void assertion(GetCredentialResponse response) {
        if (response == null || !(response.getCredential() instanceof PublicKeyCredential credential)
                || !valid(credential.getAuthenticationResponseJson())) {
            finish(Result.ERROR);
            return;
        }
        phase = VERIFICATION;
        picker = null;
        WeakReference<Passkey> target = new WeakReference<>(this);
        service.verify(request, credential.getAuthenticationResponseJson(), accepted -> {
            mainThread();
            Passkey attempt = target.get();
            if (attempt != null && attempt.phase == VERIFICATION)
                attempt.finish(Boolean.TRUE.equals(accepted) ? Result.SUCCESS : Result.ERROR);
        });
    }

    void cancel() {
        mainThread();
        if (phase == IDLE) return;
        // Consume before cancel: either hook can synchronously call back.
        phase = IDLE;
        if (picker != null) picker.cancel();
        service.cancel(request);
        finish(Result.CANCELLED);
    }

    private void finish(Result result) {
        phase = IDLE;
        Consumer<Result> deliver = completion;
        completion = null;
        service = null;
        picker = null;
        CounterActivity.Host host = owner.get();
        if (host != null && host.login == this) {
            host.login = null;
            if (host.generation != 0) deliver.accept(result);
        }
    }
}
