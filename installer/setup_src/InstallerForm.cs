using System;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.IO;
using System.Threading;
using System.Windows.Forms;

namespace LanDropSetup
{
    internal sealed class InstallerForm : Form
    {
        private readonly float _dpi;
        private readonly TextBox _pathBox;
        private readonly ModernButton _browseBtn;
        private readonly CheckBox _chkDesktop;
        private readonly CheckBox _chkStartMenu;
        private readonly CheckBox _chkLaunch;
        private readonly Label _statusLabel;
        private readonly Label _percentLabel;
        private readonly ModernProgressBar _progressBar;
        private readonly ModernButton _installBtn;
        private readonly ModernButton _cancelBtn;
        private bool _installing;
        private Point _dragStart;
        private bool _dragging;

        public InstallerForm()
        {
            using (Graphics g = Graphics.FromHwnd(IntPtr.Zero))
                _dpi = Math.Max(1.0f, g.DpiX / 96.0f);

            Text = string.Format("{0} {1} 安装向导", InstallEngine.AppName, InstallEngine.AppVersion);
            ClientSize = new Size(S(560), S(456));
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Color.White;
            Font = new Font("Microsoft YaHei UI", 9.5f);
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);

            Icon appIcon = null;
            try
            {
                appIcon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
                if (appIcon != null) Icon = appIcon;
            }
            catch { }

            int pad = S(28);
            int headerH = S(108);

            // Hero Header Banner
            Panel header = new Panel();
            header.Dock = DockStyle.Top;
            header.Height = headerH;
            header.Paint += delegate(object s, PaintEventArgs e)
            {
                Graphics g = e.Graphics;
                g.SmoothingMode = SmoothingMode.AntiAlias;
                g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
                Rectangle r = header.ClientRectangle;
                using (LinearGradientBrush br = new LinearGradientBrush(
                    r, Color.FromArgb(234, 240, 255), Color.FromArgb(232, 246, 255), 18f))
                {
                    g.FillRectangle(br, r);
                }
                using (Pen borderPen = new Pen(Color.FromArgb(226, 232, 240), 1f))
                {
                    g.DrawLine(borderPen, 0, r.Bottom - 1, r.Right, r.Bottom - 1);
                }
                // Version pill badge
                RectangleF pill = new RectangleF(S(94), S(62), S(64), S(22));
                using (GraphicsPath pillPath = UiDraw.RoundedRect(pill, S(11)))
                using (SolidBrush pillBr = new SolidBrush(Color.FromArgb(219, 234, 254)))
                {
                    g.FillPath(pillBr, pillPath);
                }
                using (Font badgeFont = new Font("Microsoft YaHei UI", 8.2f, FontStyle.Bold))
                {
                    TextRenderer.DrawText(g, "v" + InstallEngine.AppVersion, badgeFont,
                        Rectangle.Round(pill), Color.FromArgb(59, 106, 230),
                        TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter);
                }
            };
            header.MouseDown += OnHeaderMouseDown;
            header.MouseMove += OnHeaderMouseMove;
            header.MouseUp += delegate { _dragging = false; };
            Controls.Add(header);

            if (appIcon != null)
            {
                PictureBox iconBox = new PictureBox();
                iconBox.Image = appIcon.ToBitmap();
                iconBox.SizeMode = PictureBoxSizeMode.Zoom;
                iconBox.BackColor = Color.Transparent;
                iconBox.Location = new Point(pad, S(28));
                iconBox.Size = new Size(S(52), S(52));
                iconBox.MouseDown += OnHeaderMouseDown;
                iconBox.MouseMove += OnHeaderMouseMove;
                iconBox.MouseUp += delegate { _dragging = false; };
                header.Controls.Add(iconBox);
            }

            Label titleLabel = new Label();
            titleLabel.Text = "安装 " + InstallEngine.AppName;
            titleLabel.Font = new Font("Microsoft YaHei UI", 15f, FontStyle.Bold);
            titleLabel.ForeColor = Color.FromArgb(24, 32, 50);
            titleLabel.BackColor = Color.Transparent;
            titleLabel.Location = new Point(S(92), S(24));
            titleLabel.AutoSize = true;
            titleLabel.MouseDown += OnHeaderMouseDown;
            titleLabel.MouseMove += OnHeaderMouseMove;
            titleLabel.MouseUp += delegate { _dragging = false; };
            header.Controls.Add(titleLabel);

            Label subLabel = new Label();
            subLabel.Text = "局域网极速快传与群聊工具";
            subLabel.Font = new Font("Microsoft YaHei UI", 9.5f);
            subLabel.ForeColor = Color.FromArgb(100, 116, 139);
            subLabel.BackColor = Color.Transparent;
            subLabel.Location = new Point(S(166), S(63));
            subLabel.AutoSize = true;
            subLabel.MouseDown += OnHeaderMouseDown;
            subLabel.MouseMove += OnHeaderMouseMove;
            subLabel.MouseUp += delegate { _dragging = false; };
            header.Controls.Add(subLabel);

            Button closeBtn = new Button();
            closeBtn.Text = "✕";
            closeBtn.Font = new Font("Microsoft YaHei UI", 10f);
            closeBtn.ForeColor = Color.FromArgb(100, 116, 139);
            closeBtn.BackColor = Color.Transparent;
            closeBtn.FlatStyle = FlatStyle.Flat;
            closeBtn.FlatAppearance.BorderSize = 0;
            closeBtn.FlatAppearance.MouseOverBackColor = Color.FromArgb(226, 232, 240);
            closeBtn.Size = new Size(S(36), S(32));
            closeBtn.Location = new Point(S(560) - S(44), S(10));
            closeBtn.Cursor = Cursors.Hand;
            closeBtn.Click += delegate { if (!_installing) Close(); };
            header.Controls.Add(closeBtn);

            // Install Path Section
            Label pathLabel = new Label();
            pathLabel.Text = "安装位置";
            pathLabel.Font = new Font("Microsoft YaHei UI", 9.5f, FontStyle.Bold);
            pathLabel.ForeColor = Color.FromArgb(51, 65, 85);
            pathLabel.Location = new Point(pad, headerH + S(22));
            pathLabel.AutoSize = true;
            Controls.Add(pathLabel);

            Panel pathCard = new Panel();
            pathCard.Location = new Point(pad, headerH + S(48));
            pathCard.Size = new Size(S(560) - pad * 2 - S(104), S(40));
            pathCard.BackColor = Color.FromArgb(248, 250, 252);
            pathCard.Paint += delegate(object s, PaintEventArgs e)
            {
                e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
                RectangleF r = new RectangleF(0.5f, 0.5f, pathCard.Width - 1.5f, pathCard.Height - 1.5f);
                using (GraphicsPath p = UiDraw.RoundedRect(r, S(10)))
                using (Pen pen = new Pen(Color.FromArgb(203, 213, 225), 1f))
                    e.Graphics.DrawPath(pen, p);
            };
            Controls.Add(pathCard);

            _pathBox = new TextBox();
            _pathBox.Text = InstallEngine.DefaultInstallDir();
            _pathBox.BorderStyle = BorderStyle.None;
            _pathBox.BackColor = Color.FromArgb(248, 250, 252);
            _pathBox.ForeColor = Color.FromArgb(24, 32, 50);
            _pathBox.Font = new Font("Microsoft YaHei UI", 9.5f);
            _pathBox.Location = new Point(S(12), S(10));
            _pathBox.Size = new Size(pathCard.Width - S(24), S(22));
            pathCard.Controls.Add(_pathBox);

            _browseBtn = new ModernButton();
            _browseBtn.Text = "更改目录";
            _browseBtn.Font = new Font("Microsoft YaHei UI", 9f);
            _browseBtn.Location = new Point(pathCard.Right + S(10), pathCard.Top);
            _browseBtn.Size = new Size(S(94), S(40));
            _browseBtn.Click += OnBrowseClicked;
            Controls.Add(_browseBtn);

            // Options Checkboxes
            int optY = headerH + S(108);
            _chkDesktop = CreateOptionCheckBox("创建桌面快捷方式", pad, optY);
            _chkStartMenu = CreateOptionCheckBox("创建开始菜单快捷方式", pad, optY + S(34));
            _chkLaunch = CreateOptionCheckBox("安装完成后立即启动 " + InstallEngine.AppName, pad, optY + S(68));
            Controls.Add(_chkDesktop);
            Controls.Add(_chkStartMenu);
            Controls.Add(_chkLaunch);

            // Progress Section
            int progY = S(344);
            _statusLabel = new Label();
            _statusLabel.Text = "准备就绪，点击「立即安装」开始";
            _statusLabel.ForeColor = Color.FromArgb(100, 116, 139);
            _statusLabel.Font = new Font("Microsoft YaHei UI", 9f);
            _statusLabel.Location = new Point(pad, progY);
            _statusLabel.Size = new Size(S(420), S(22));
            Controls.Add(_statusLabel);

            _percentLabel = new Label();
            _percentLabel.Text = "0%";
            _percentLabel.ForeColor = Color.FromArgb(79, 125, 243);
            _percentLabel.Font = new Font("Microsoft YaHei UI", 9f, FontStyle.Bold);
            _percentLabel.TextAlign = ContentAlignment.MiddleRight;
            _percentLabel.Location = new Point(S(560) - pad - S(64), progY);
            _percentLabel.Size = new Size(S(64), S(22));
            Controls.Add(_percentLabel);

            _progressBar = new ModernProgressBar();
            _progressBar.Location = new Point(pad, progY + S(26));
            _progressBar.Size = new Size(S(560) - pad * 2, S(8));
            Controls.Add(_progressBar);

            // Footer Action Buttons
            int btnY = S(394);
            _cancelBtn = new ModernButton();
            _cancelBtn.Text = "取消";
            _cancelBtn.Font = new Font("Microsoft YaHei UI", 9.5f);
            _cancelBtn.Location = new Point(S(560) - pad - S(92), btnY);
            _cancelBtn.Size = new Size(S(92), S(38));
            _cancelBtn.Click += delegate { if (!_installing) Close(); };
            Controls.Add(_cancelBtn);

            _installBtn = new ModernButton();
            _installBtn.Primary = true;
            _installBtn.Text = "立即安装";
            _installBtn.Font = new Font("Microsoft YaHei UI", 9.5f, FontStyle.Bold);
            _installBtn.Location = new Point(_cancelBtn.Left - S(12) - S(124), btnY);
            _installBtn.Size = new Size(S(124), S(38));
            _installBtn.Click += OnInstallClicked;
            Controls.Add(_installBtn);
        }

        private int S(int logicalPx) { return (int)Math.Round(logicalPx * _dpi); }

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            using (Pen borderPen = new Pen(Color.FromArgb(203, 213, 225), 1f))
                e.Graphics.DrawRectangle(borderPen, 0, 0, Width - 1, Height - 1);
        }

        private void OnHeaderMouseDown(object sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;
            _dragging = true;
            _dragStart = Cursor.Position;
        }

        private void OnHeaderMouseMove(object sender, MouseEventArgs e)
        {
            if (!_dragging) return;
            Point cur = Cursor.Position;
            Location = new Point(Location.X + cur.X - _dragStart.X, Location.Y + cur.Y - _dragStart.Y);
            _dragStart = cur;
        }

        private CheckBox CreateOptionCheckBox(string text, int left, int top)
        {
            CheckBox cb = new CheckBox();
            cb.Text = "  " + text;
            cb.Checked = true;
            cb.ForeColor = Color.FromArgb(30, 41, 59);
            cb.Font = new Font("Microsoft YaHei UI", 9.5f);
            cb.Location = new Point(left, top);
            cb.Size = new Size(S(440), S(28));
            cb.Cursor = Cursors.Hand;
            return cb;
        }

        private void OnBrowseClicked(object sender, EventArgs e)
        {
            using (FolderBrowserDialog dlg = new FolderBrowserDialog())
            {
                dlg.Description = "选择 " + InstallEngine.AppName + " 安装目录";
                dlg.SelectedPath = _pathBox.Text;
                if (dlg.ShowDialog(this) == DialogResult.OK)
                    _pathBox.Text = dlg.SelectedPath;
            }
        }

        private void OnInstallClicked(object sender, EventArgs e)
        {
            if (_installing) return;
            _installing = true;
            SetControlsEnabled(false);

            InstallOptions options = new InstallOptions
            {
                InstallDir = _pathBox.Text,
                CreateDesktopShortcut = _chkDesktop.Checked,
                CreateStartMenuShortcut = _chkStartMenu.Checked
            };
            bool launchAfter = _chkLaunch.Checked;

            Thread worker = new Thread(delegate()
            {
                try
                {
                    string exePath = InstallEngine.Install(options, UpdateProgress);
                    BeginInvoke((Action)delegate()
                    {
                        _installing = false;
                        MessageBox.Show(this,
                            string.Format("{0} 已成功安装至：\n{1}", InstallEngine.AppName, options.InstallDir),
                            "安装完成", MessageBoxButtons.OK, MessageBoxIcon.Information);
                        if (launchAfter)
                        {
                            ProcessStartInfo psi = new ProcessStartInfo(exePath);
                            psi.WorkingDirectory = Path.GetDirectoryName(exePath);
                            Process.Start(psi);
                        }
                        Close();
                    });
                }
                catch (Exception ex)
                {
                    BeginInvoke((Action)delegate()
                    {
                        _installing = false;
                        SetControlsEnabled(true);
                        _statusLabel.Text = "安装失败";
                        MessageBox.Show(this, "安装过程中发生错误：\n" + ex.Message,
                            "安装失败", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    });
                }
            });
            worker.IsBackground = true;
            worker.Start();
        }

        private void UpdateProgress(int percent, string status)
        {
            if (IsDisposed) return;
            BeginInvoke((Action)delegate()
            {
                int clamped = Math.Max(0, Math.Min(100, percent));
                _progressBar.Value = clamped;
                _percentLabel.Text = clamped + "%";
                _statusLabel.Text = status;
            });
        }

        private void SetControlsEnabled(bool enabled)
        {
            _pathBox.Enabled = enabled;
            _browseBtn.Enabled = enabled;
            _chkDesktop.Enabled = enabled;
            _chkStartMenu.Enabled = enabled;
            _chkLaunch.Enabled = enabled;
            _installBtn.Enabled = enabled;
            _cancelBtn.Enabled = enabled;
        }
    }
}
