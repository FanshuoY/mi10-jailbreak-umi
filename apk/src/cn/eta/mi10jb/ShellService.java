package cn.eta.mi10jb;

import android.os.Binder;
import android.os.IBinder;
import android.os.Parcel;
import android.os.RemoteException;

import java.io.File;
import java.io.RandomAccessFile;
import java.util.Arrays;

/**
 * Runs inside the process Shizuku spawns with shell identity (uid 2000,
 * u:r:shell:s0, Seccomp 0). Started by Shizuku as a UserService.
 *
 * Two transactions:
 *   1: run(String cmd)                          -> (int rc, String out)
 *   2: writeChunk(String path, long off, byte[]) -> (int rc, String msg)
 */
public class ShellService extends Binder {

    static final String DESCRIPTOR = "cn.eta.mi10jb.IShellService";

    static final int TRANSACTION_run = 1;
    static final int TRANSACTION_writeChunk = 2;

    static final int OK = 0;
    static final int ERR = 1;

    static final int CHUNK_SIZE = 64 * 1024;

    public ShellService() {
    }

    @Override
    protected boolean onTransact(int code, Parcel data, Parcel reply, int flags)
            throws RemoteException {
        if (code == TRANSACTION_run) {
            data.enforceInterface(DESCRIPTOR);
            String command = data.readString();
            String out;
            int rc;
            try {
                out = runCommand(command);
                rc = OK;
            } catch (Throwable t) {
                out = "jb: " + t;
                rc = ERR;
            }
            return reply(reply, rc, out);
        }
        if (code == TRANSACTION_writeChunk) {
            data.enforceInterface(DESCRIPTOR);
            String path = data.readString();
            long offset = data.readLong();
            byte[] chunk = data.createByteArray();
            String out;
            int rc;
            try {
                File f = new File(path);
                File p = f.getParentFile();
                if (p != null && !p.exists()) p.mkdirs();
                try (RandomAccessFile raf = new RandomAccessFile(path, "rw")) {
                    raf.seek(offset);
                    raf.write(chunk);
                }
                out = path + "@" + offset + " +" + chunk.length;
                rc = OK;
            } catch (Throwable t) {
                out = "jb: " + t;
                rc = ERR;
            }
            return reply(reply, rc, out);
        }
        return super.onTransact(code, data, reply, flags);
    }

    private boolean reply(Parcel reply, int rc, String out) {
        if (reply != null) {
            reply.writeNoException();
            reply.writeInt(rc);
            reply.writeString(out);
        }
        return true;
    }

    private String runCommand(String command) throws Exception {
        ProcessBuilder pb = new ProcessBuilder("/system/bin/sh", "-c", command);
        pb.redirectErrorStream(true);
        Process p = pb.start();
        StringBuilder sb = new StringBuilder();
        try (java.io.InputStream in = p.getInputStream()) {
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) {
                sb.append(new String(buf, 0, n));
            }
        }
        p.waitFor();
        return sb.toString();
    }

    /** Client-side handle on the binder Shizuku handed us. */
    static final class Proxy {
        private final IBinder remote;

        Proxy(IBinder remote) {
            this.remote = remote;
        }

        IBinder asBinder() {
            return remote;
        }

        String run(String command) throws RemoteException {
            Parcel data = Parcel.obtain();
            Parcel reply = Parcel.obtain();
            try {
                data.writeInterfaceToken(DESCRIPTOR);
                data.writeString(command);
                remote.transact(TRANSACTION_run, data, reply, 0);
                reply.readException();
                reply.readInt();
                return reply.readString();
            } finally {
                reply.recycle();
                data.recycle();
            }
        }

        void writeFile(String path, byte[] bytes) throws RemoteException {
            run("rm -f " + path);
            for (int off = 0; off < bytes.length; off += CHUNK_SIZE) {
                int len = Math.min(CHUNK_SIZE, bytes.length - off);
                writeChunk(path, off, Arrays.copyOfRange(bytes, off, off + len));
            }
        }

        private void writeChunk(String path, long offset, byte[] chunk)
                throws RemoteException {
            Parcel data = Parcel.obtain();
            Parcel reply = Parcel.obtain();
            try {
                data.writeInterfaceToken(DESCRIPTOR);
                data.writeString(path);
                data.writeLong(offset);
                data.writeByteArray(chunk);
                remote.transact(TRANSACTION_writeChunk, data, reply, 0);
                reply.readException();
                reply.readInt();
                reply.readString();
            } finally {
                reply.recycle();
                data.recycle();
            }
        }
    }
}
