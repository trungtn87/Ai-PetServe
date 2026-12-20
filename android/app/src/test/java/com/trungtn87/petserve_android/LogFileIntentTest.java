package com.trungtn87.petserve_android;

import static org.junit.Assert.*;

import android.app.Application;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Parcel;
import androidx.core.content.FileProvider;
import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.RuntimeEnvironment;
import org.robolectric.annotation.Config;

@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34, application = Application.class)
public class LogFileIntentTest {
    // FileProvider kiểm tra tiền tố với "/" của Android, kể cả khi JVM chạy trên Windows.
    private static File androidFile(File dir, String name) {
        if (File.separatorChar == '/') return new File(dir, name);
        return new File(dir, name) {
            @Override public String getCanonicalPath() throws IOException {
                return getParentFile().getCanonicalPath() + "/" + getName();
            }
        };
    }

    @Test public void fullLogGrantsReadOnlyAccessWithoutParcelingContents() throws Exception {
        Context context = RuntimeEnvironment.getApplication();
        File file = androidFile(new File(context.getFilesDir(), "logs"), "petserve-z.log");
        assertNull(PetserveAndroidPlugin.logFileIntent(context, file));
        Files.createDirectories(file.getParentFile().toPath());
        Files.write(file.toPath(), new byte[256 * 1024]);

        Intent send = PetserveAndroidPlugin.logFileIntent(context, file);
        Uri uri = send.getParcelableExtra(Intent.EXTRA_STREAM, Uri.class);
        assertEquals(Intent.ACTION_SEND, send.getAction());
        assertEquals("content", uri.getScheme());
        assertEquals(context.getPackageName() + ".logs", uri.getAuthority());
        assertEquals(file.getName(), uri.getLastPathSegment());
        assertEquals(uri, send.getClipData().getItemAt(0).getUri());
        assertEquals(Intent.FLAG_GRANT_READ_URI_PERMISSION, send.getFlags());
        assertFalse(send.hasExtra(Intent.EXTRA_TEXT));
        assertFalse(context.getPackageManager().resolveContentProvider(uri.getAuthority(), 0).exported);
        assertThrows(IllegalArgumentException.class, () -> FileProvider.getUriForFile(
            context, uri.getAuthority(), androidFile(context.getFilesDir(), "outside.log")));

        Parcel parcel = Parcel.obtain();
        try {
            Intent.createChooser(send, "Test").writeToParcel(parcel, 0);
            assertTrue(parcel.dataSize() < 4096);
        } finally {
            parcel.recycle();
        }
    }
}
