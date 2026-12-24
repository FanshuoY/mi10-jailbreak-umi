package cn.eta.mi10jb;

import android.app.Activity;
import android.content.ComponentName;
import android.content.Intent;
import android.content.ServiceConnection;
import android.content.pm.PackageManager;
import android.graphics.Color;
import android.graphics.Typeface;
import android.os.Bundle;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.os.RemoteException;
import android.text.method.ScrollingMovementMethod;
import android.util.Log;
import android.util.TypedValue;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.concurrent.atomic.AtomicBoolean;

import rikka.shizuku.Shizuku;

/**
 * 小米10 (umi) 一键临时越狱。
 * Shizuku 授权后，把 assets 里的载荷推送到 /data/local/tmp/mi10-jb，
 * 以 shell(uid 2000) 身份跑 mi10_jailbreak.sh。
 */
public class RunActivity extends Activity {

    private static final String TAG = "Mi10JB";
    private static final String SHIZUKU_PKG = "moe.shizuku.privileged.api";
    private static final String STAGE = "/data/local/tmp/mi10-jb";

    private static final String[] ASSETS = {
            "gl12-ndk", "setuproot", "kernelsu-umi.ko", "ksu-setup.sh", "mi10_jailbreak.sh"
    };

    private static final int REQ_PERMISSION = 1001;

    private final Handler ui = new Handler(Looper.getMainLooper());
    private final AtomicBoolean running = new AtomicBoolean(false);

    private TextView status;
    private Button runBtn;
    private Button shizukuBtn;
    private TextView logView;

    private volatile ShellService.Proxy service;
    private final Object serviceLock = new Object();

    // ---------------------------------------------------------------- lifecycle

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        buildUi();

        Shizuku.addBinderReceivedListenerSticky(onBinderReceived);
        Shizuku.addBinderDeadListener(onBinderDead);
        Shizuku.addRequestPermissionResultListener(onPermissionResult);

        refreshState();
    }

    @Override
    protected void onDestroy() {
        Shizuku.removeBinderReceivedListener(onBinderReceived);
        Shizuku.removeBinderDeadListener(onBinderDead);
        Shizuku.removeRequestPermissionResultListener(onPermissionResult);
        super.onDestroy();
    }

    private int dp(int v) {
        return (int) TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v,
                getResources().getDisplayMetrics());
    }

    private void buildUi() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(16), dp(24), dp(16), dp(16));
        root.setBackgroundColor(Color.WHITE);

        TextView title = new TextView(this);
        title.setText("小米10 (umi) 临时越狱");
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 20);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        title.setTextColor(Color.BLACK);
        root.addView(title);

        status = new TextView(this);
        status.setText("检查 Shizuku 状态…");
        status.setTextSize(TypedValue.COMPLEX_UNIT_SP, 15);
        status.setPadding(0, dp(8), 0, dp(8));
        status.setTextColor(Color.DKGRAY);
        root.addView(status);

        runBtn = new Button(this);
        runBtn.setText("开始越狱");
        runBtn.setTextSize(TypedValue.COMPLEX_UNIT_SP, 18);
        runBtn.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                onRunClicked();
            }
        });
        root.addView(runBtn);

        shizukuBtn = new Button(this);
        shizukuBtn.setText("打开 Shizuku");
        shizukuBtn.setOnClickListener(new View.OnClickListener() {
            @Override
            public void onClick(View v) {
                openShizuku();
            }
        });
        root.addView(shizukuBtn);

        ScrollView scroll = new ScrollView(this);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 0, 1f);
        lp.topMargin = dp(8);
        scroll.setLayoutParams(lp);

        logView = new TextView(this);
        logView.setTextSize(TypedValue.COMPLEX_UNIT_SP, 12);
        logView.setTypeface(Typeface.MONOSPACE);
        logView.setTextColor(Color.rgb(30, 30, 30));
        logView.setMovementMethod(new ScrollingMovementMethod());
        scroll.addView(logView);
        root.addView(scroll);

        setContentView(root);
    }

    // ------------------------------------------------------------------ shizuku

    private final Shizuku.OnBinderReceivedListener onBinderReceived =
            new Shizuku.OnBinderReceivedListener() {
                @Override
                public void onBinderReceived() {
                    refreshState();
                }
            };

    private final Shizuku.OnBinderDeadListener onBinderDead =
            new Shizuku.OnBinderDeadListener() {
                @Override
                public void onBinderDead() {
                    ui.post(new Runnable() {
                        @Override
                        public void run() {
                            updateStatus("Shizuku 已断开", Color.RED);
                        }
                    });
                }
            };

    private final Shizuku.OnRequestPermissionResultListener onPermissionResult =
            new Shizuku.OnRequestPermissionResultListener() {
                @Override
                public void onRequestPermissionResult(int requestCode, int grantResult) {
                    if (requestCode != REQ_PERMISSION) return;
                    if (grantResult == PackageManager.PERMISSION_GRANTED) {
                        refreshState();
                    } else {
                        updateStatus("Shizuku 权限被拒绝，请在 Shizuku 里重新授权", Color.RED);
                    }
                }
            };

    private void refreshState() {
        if (!Shizuku.pingBinder()) {
            updateStatus("Shizuku 未运行：先用无线调试/adb 启动 Shizuku，再回来点「开始越狱」", Color.RED);
            return;
        }
        int perm = Shizuku.checkSelfPermission();
        if (perm == PackageManager.PERMISSION_GRANTED) {
            updateStatus("Shizuku 已就绪，已授权 ✔", Color.rgb(0, 128, 0));
        } else if (Shizuku.shouldShowRequestPermissionRationale()) {
            updateStatus("权限被拒过，请在 Shizuku 里给「小米10越狱」授权", Color.RED);
        } else {
            updateStatus("请求 Shizuku 权限…", Color.DKGRAY);
            Shizuku.requestPermission(REQ_PERMISSION);
        }
    }

    private void openShizuku() {
        Intent i = new Intent();
        i.setComponent(new ComponentName(SHIZUKU_PKG, "moe.shizuku.manager.MainActivity"));
        try {
            startActivity(i);
        } catch (Throwable t) {
            try {
                Intent launch = getPackageManager().getLaunchIntentForPackage(SHIZUKU_PKG);
                if (launch != null) startActivity(launch);
                else updateStatus("没找到 Shizuku 应用（" + SHIZUKU_PKG + "）", Color.RED);
            } catch (Throwable t2) {
                updateStatus("打开 Shizuku 失败: " + t2, Color.RED);
            }
        }
    }

    // ------------------------------------------------------------------- actions

    private void onRunClicked() {
        if (running.get()) return;
        if (!Shizuku.pingBinder()) {
            updateStatus("Shizuku 未运行", Color.RED);
            openShizuku();
            return;
        }
        if (Shizuku.checkSelfPermission() != PackageManager.PERMISSION_GRANTED) {
            Shizuku.requestPermission(REQ_PERMISSION);
            return;
        }
        if (!running.compareAndSet(false, true)) return;
        runBtn.setEnabled(false);
        logView.setText("");
        updateStatus("运行中…", Color.DKGRAY);
        new Thread(new Runnable() {
            @Override
            public void run() {
                try {
                    runChain();
                } catch (Throwable t) {
                    step("异常: " + t);
                    finish(false, "出错: " + t);
                }
            }
        }, "mi10jb").start();
    }

    private Shizuku.UserServiceArgs userServiceArgs() {
        return new Shizuku.UserServiceArgs(
                new ComponentName(getPackageName(), ShellService.class.getName()))
                .daemon(false)
                .processNameSuffix("shell")
                .version(1);
    }

    private final ServiceConnection connection = new ServiceConnection() {
        @Override
        public void onServiceConnected(ComponentName name, IBinder binder) {
            service = new ShellService.Proxy(binder);
            synchronized (serviceLock) {
                serviceLock.notifyAll();
            }
        }

        @Override
        public void onServiceDisconnected(ComponentName name) {
            service = null;
            synchronized (serviceLock) {
                serviceLock.notifyAll();
            }
        }
    };

    private boolean bindService() {
        for (int attempt = 1; attempt <= 3; attempt++) {
            if (service != null) return true;
            step("绑定 shell 身份服务（第 " + attempt + " 次）");
            try {
                Shizuku.bindUserService(userServiceArgs(), connection);
            } catch (Throwable t) {
                Log.w(TAG, "bind threw", t);
            }
            long deadline = System.currentTimeMillis() + 20000L;
            while (service == null && System.currentTimeMillis() < deadline) {
                synchronized (serviceLock) {
                    if (service == null) {
                        try {
                            serviceLock.wait(500L);
                        } catch (InterruptedException e) {
                            Thread.currentThread().interrupt();
                            return false;
                        }
                    }
                }
            }
            if (service != null) return true;
        }
        return false;
    }

    private String shell(String cmd) throws RemoteException {
        ShellService.Proxy s = service;
        if (s == null) throw new RemoteException("service not bound");
        return s.run(cmd);
    }

    private byte[] readAsset(String name) throws Exception {
        InputStream in = getAssets().open(name);
        ByteArrayOutputStream bo = new ByteArrayOutputStream();
        byte[] buf = new byte[65536];
        int n;
        while ((n = in.read(buf)) > 0) bo.write(buf, 0, n);
        in.close();
        return bo.toByteArray();
    }

    private void runChain() throws Exception {
        if (!bindService()) {
            finish(false, "无法连接 Shizuku 服务，确认 Shizuku 已启动");
            return;
        }

        String mods = shell("cat /proc/modules 2>/dev/null");
        if (mods.contains("kernelsu")) {
            step("本 boot 已经越狱（kernelsu 已加载）");
            String r = shell("su -c 'id; getenforce' 2>&1");
            step(r.trim());
            finish(true, "本 boot 已越狱");
            return;
        }

        step("推送载荷到 " + STAGE);
        shell("rm -rf " + STAGE + " && mkdir -p " + STAGE + " && chmod 777 " + STAGE);
        ShellService.Proxy s = service;
        for (String name : ASSETS) {
            byte[] data = readAsset(name);
            s.writeFile(STAGE + "/" + name, data);
            step("  " + name + "  " + data.length + " bytes");
        }
        shell("chmod 777 " + STAGE + "/* && sync");
        step("载荷就绪，开始执行 mi10_jailbreak.sh（可能等待 load 降到 2.0 以下，请耐心）");

        String out = shell("sh " + STAGE + "/mi10_jailbreak.sh 2>&1");
        step(out.trim());

        String mods2 = shell("cat /proc/modules 2>/dev/null");
        if (mods2.contains("kernelsu")) {
            String r = shell("su -c 'id; getenforce' 2>&1");
            step(r.trim());
            finish(true, "越狱成功：su 可用");
        } else {
            step("日志尾部：");
            step(shell("tail -n 15 /data/local/tmp/gl12.log 2>/dev/null; echo ---; cat /data/local/tmp/mi10/setuproot.out 2>/dev/null | tail -20").trim());
            finish(false, "没成功，看日志（失败后请重启手机再试）");
        }
    }

    // -------------------------------------------------------------------- utils

    private void step(String msg) {
        final String text = msg + "\n";
        ui.post(new Runnable() {
            @Override
            public void run() {
                logView.append(text);
            }
        });
    }

    private void updateStatus(final String msg, final int color) {
        ui.post(new Runnable() {
            @Override
            public void run() {
                status.setText(msg);
                status.setTextColor(color);
            }
        });
    }

    private void finish(final boolean ok, final String msg) {
        ui.post(new Runnable() {
            @Override
            public void run() {
                running.set(false);
                runBtn.setEnabled(true);
                updateStatus(msg, ok ? Color.rgb(0, 128, 0) : Color.RED);
            }
        });
    }
}
