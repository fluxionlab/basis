package lab.fluxion.basis;

import static org.junit.Assert.*;

import android.os.CancellationSignal;
import android.os.Looper;
import android.util.Base64;
import android.util.Log;
import androidx.credentials.CredentialManagerCallback;
import androidx.credentials.GetCredentialRequest;
import androidx.credentials.GetCredentialResponse;
import androidx.credentials.GetPublicKeyCredentialOption;
import androidx.credentials.PublicKeyCredential;
import androidx.credentials.exceptions.GetCredentialCancellationException;
import androidx.credentials.exceptions.GetCredentialException;
import androidx.credentials.exceptions.GetCredentialUnknownException;
import androidx.credentials.exceptions.NoCredentialException;
import androidx.test.ext.junit.runners.AndroidJUnit4;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;
import java.util.UUID;
import java.util.function.BiConsumer;
import java.util.function.Consumer;
import org.json.JSONException;
import org.json.JSONObject;
import org.junit.Test;
import org.junit.runner.RunWith;

@RunWith(AndroidJUnit4.class)
public final class PasskeyTest extends EditorDevice implements Passkey.Service {
    private int fetches, cancels;
    private UUID attempt;
    private String assertion;
    private boolean synchronous, configured;
    private BiConsumer<String, byte[]> challenge;
    private final List<Consumer<Boolean>> verdicts = new ArrayList<>();
    private final List<CancellationSignal> pickers = new ArrayList<>();
    private CredentialManagerCallback<GetCredentialResponse, GetCredentialException> receiver;

    private byte[] sample() {
        byte[] bytes = new byte[32];
        bytes[0] = 8;
        bytes[1] = (byte) fetches;
        return bytes;
    }

    @Override public boolean available(String domain, String application) {
        assertTrue("login.invalid".equals(domain));
        assertTrue(root.getContext().getPackageName().equals(application));
        return configured;
    }

    @Override public void begin(UUID request, BiConsumer<String, byte[]> reply) {
        assertNotNull(request);
        assertFalse(request.equals(attempt));
        attempt = request;
        fetches++;
        challenge = reply;
        if (synchronous) reply.accept("login.invalid", sample());
    }

    @Override public void verify(UUID request, String json, Consumer<Boolean> reply) {
        assertTrue(request.equals(attempt));
        assertTrue(assertion.equals(json));
        verdicts.add(reply);
        if (synchronous) reply.accept(true);
    }

    @Override public void cancel(UUID request) {
        assertTrue(request.equals(attempt));
        cancels++;
    }

    @Override Replay newHost() {
        return new Replay(root, density) {
            @Override void showPasskey(GetCredentialRequest request, CancellationSignal signal,
                    CredentialManagerCallback<GetCredentialResponse, GetCredentialException> callback) {
                assertEquals(1, request.getCredentialOptions().size());
                GetPublicKeyCredentialOption option = (GetPublicKeyCredentialOption) request.getCredentialOptions().get(0);
                try {
                    JSONObject options = new JSONObject(option.getRequestJson());
                    assertTrue("login.invalid".equals(options.getString("rpId")));
                    assertTrue(Arrays.equals(sample(), Base64.decode(options.getString("challenge"), Base64.URL_SAFE)));
                } catch (JSONException e) {
                    fail("Malformed credential request");
                }
                assertFalse(signal.isCanceled());
                pickers.add(signal);
                receiver = callback;
            }
        };
    }

    private List<Object> baseline(Replay h) {
        List<Object> values = new ArrayList<>();
        for (int i = 0; i < 34; i++) values.add(h.read(i));
        EditorColumn column = h.editors;
        values.addAll(Arrays.asList(h.commits, h.measured, column.frameWrites, column.updates,
                column.layouts, column.measures, column.decisions));
        for (EditorColumn.Field field : fields(column)) {
            values.addAll(Arrays.asList(field, field.key, field.tag, field.getText().toString(),
                    field.version(), field.isFocused(), field.getLeft(), field.getTop(), field.getRight(), field.getBottom()));
        }
        return values;
    }

    private void runPath(CounterActivity activity, int path) {
        synchronous = false;
        fetches = cancels = 0;
        verdicts.clear();
        pickers.clear();
        Replay h = mount(null), next = null;
        activity.host = h;
        layout(root);
        assertEquals(3, h.editors.fields.size());
        List<Object> baseline = baseline(h);
        StringBuilder events = new StringBuilder();
        String[] expected = PasskeyJourney.COUNTS[path].split(" ");
        int step = 0;
        for (String op : PasskeyJourney.PATHS[path].split(" ")) {
            switch (op) {
                case "noDomain", "noIdentity", "noService", "noTestAccount", "wrongIdentity", "begin", "sync" -> {
                    synchronous = op.equals("sync");
                    configured = !op.equals("noTestAccount");
                    String identity = op.equals("noIdentity") ? null : op.equals("wrongIdentity")
                            ? "other.invalid" : activity.getPackageName();
                    activity.signInWithPasskey(op.equals("noDomain") ? null : "login.invalid",
                            identity, op.equals("noService") ? null : this, result -> {
                                assertSame(Looper.getMainLooper(), Looper.myLooper());
                                events.append(switch (result) {
                                    case SUCCESS -> 'S';
                                    case CANCELLED -> 'C';
                                    case UNAVAILABLE -> 'U';
                                    case ERROR -> 'E';
                                });
                            });
                }
                case "failure" -> challenge.accept("login.invalid", null);
                case "wrongDomain" -> challenge.accept("other.invalid", sample());
                case "challenge" -> challenge.accept("login.invalid", sample());
                case "assertion", "malformed" -> {
                    assertion = "{\"type\":\"public-key\",\"id\":\"" + fetches
                            + "\",\"response\":{\"clientDataJSON\":\"AQ\",\"authenticatorData\":\"Ag\""
                            + (op.equals("assertion") ? ",\"signature\":\"Aw\"" : "") + "}}";
                    receiver.onResult(new GetCredentialResponse(new PublicKeyCredential(assertion)));
                }
                case "dismiss" -> receiver.onError(new GetCredentialCancellationException());
                case "unavailable" -> receiver.onError(new NoCredentialException());
                case "error" -> receiver.onError(new GetCredentialUnknownException());
                case "cancel" -> activity.cancelPasskey();
                case "close" -> close(h);
                case "inherit" -> {
                    next = mount(h);
                    activity.host = next;
                }
                case "oldAccept" -> verdicts.get(0).accept(true);
                case "accept", "reject", "offline" ->
                    verdicts.get(verdicts.size() - 1).accept(op.equals("offline") ? null : op.equals("accept"));
                default -> fail("Unknown Passkey action");
            }
            if (h.generation != 0) {
                assertFalse(h.pending);
                assertTrue(baseline.equals(baseline(h)));
            }
            if (next != null) assertNull(next.login);
            int stops = 0;
            for (CancellationSignal signal : pickers) if (signal.isCanceled()) stops++;
            String counts = "" + fetches + pickers.size() + verdicts.size() + cancels + stops
                    + (h.login == null ? 0 : 1) + (events.length() == 0 ? "-" : events.toString());
            Log.i("Basis", "Passkey path=" + path + " step=" + step + " op=" + op + " counts=" + counts);
            assertEquals(expected[step++], counts);
        }
        assertNull(h.login);
        if (next != null) close(next);
        else if (h.generation != 0) close(h);
        challenge = null;
        receiver = null;
        assertion = null;
        verdicts.clear();
        pickers.clear();
    }

    @Test public void login() {
        device(activity -> {
            try {
                for (int path = 0; path < PasskeyJourney.PATHS.length; path++) runPath(activity, path);
            } finally {
                activity.host = application;
            }
        });
    }
}
