using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Text;
using System.Windows.Forms;

namespace LanDropSetup
{
    internal static class UiDraw
    {
        public static GraphicsPath RoundedRect(RectangleF r, float radius)
        {
            GraphicsPath path = new GraphicsPath();
            float d = Math.Min(radius * 2f, Math.Min(r.Width, r.Height));
            if (d <= 0.5f)
            {
                path.AddRectangle(r);
                return path;
            }
            path.AddArc(r.X, r.Y, d, d, 180, 90);
            path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            path.CloseFigure();
            return path;
        }
    }

    internal sealed class ModernButton : Control
    {
        private bool _hovered;
        private bool _pressed;

        public bool Primary { get; set; }
        public float CornerRadius { get; set; }
        public Color BorderColor { get; set; }
        public Color NormalBg { get; set; }
        public Color HoverBg { get; set; }

        public ModernButton()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw | ControlStyles.UserPaint, true);
            Cursor = Cursors.Hand;
            CornerRadius = 10f;
            NormalBg = Color.FromArgb(241, 245, 249);
            HoverBg = Color.FromArgb(226, 232, 240);
            BorderColor = Color.FromArgb(203, 213, 225);
            ForeColor = Color.FromArgb(51, 65, 85);
        }

        protected override void OnMouseEnter(EventArgs e) { _hovered = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { _hovered = false; _pressed = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnMouseDown(MouseEventArgs e) { if (e.Button == MouseButtons.Left) { _pressed = true; Invalidate(); } base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { _pressed = false; Invalidate(); base.OnMouseUp(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;

            RectangleF rect = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            using (GraphicsPath path = UiDraw.RoundedRect(rect, CornerRadius))
            {
                if (Primary)
                {
                    Color c1 = !Enabled ? Color.FromArgb(148, 163, 184)
                        : (_pressed ? Color.FromArgb(59, 106, 230) : (_hovered ? Color.FromArgb(90, 134, 247) : Color.FromArgb(79, 125, 243)));
                    Color c2 = !Enabled ? Color.FromArgb(148, 163, 184)
                        : (_pressed ? Color.FromArgb(109, 77, 235) : (_hovered ? Color.FromArgb(136, 106, 253) : Color.FromArgb(124, 92, 252)));
                    using (LinearGradientBrush br = new LinearGradientBrush(rect, c1, c2, 0f))
                        g.FillPath(br, path);
                }
                else
                {
                    Color bg = !Enabled ? Color.FromArgb(241, 245, 249) : (_hovered ? HoverBg : NormalBg);
                    using (SolidBrush br = new SolidBrush(bg))
                        g.FillPath(br, path);
                    using (Pen pen = new Pen(BorderColor, 1f))
                        g.DrawPath(pen, path);
                }
            }

            Color textCol = Primary ? Color.White : (Enabled ? ForeColor : Color.FromArgb(148, 163, 184));
            TextRenderer.DrawText(g, Text, Font, ClientRectangle, textCol,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.SingleLine);
        }
    }

    internal sealed class ModernProgressBar : Control
    {
        private int _value;
        public int Value
        {
            get { return _value; }
            set { _value = Math.Max(0, Math.Min(100, value)); Invalidate(); }
        }

        public ModernProgressBar()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.ResizeRedraw | ControlStyles.UserPaint, true);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;

            RectangleF track = new RectangleF(0f, 0f, Width - 1f, Height - 1f);
            float radius = track.Height / 2f;
            using (GraphicsPath trackPath = UiDraw.RoundedRect(track, radius))
            using (SolidBrush trackBr = new SolidBrush(Color.FromArgb(226, 232, 240)))
            {
                g.FillPath(trackBr, trackPath);
            }

            if (_value <= 0) return;
            float fillW = Math.Max(track.Height, track.Width * (_value / 100f));
            RectangleF fillRect = new RectangleF(0f, 0f, Math.Min(track.Width, fillW), track.Height);
            using (GraphicsPath fillPath = UiDraw.RoundedRect(fillRect, radius))
            using (LinearGradientBrush br = new LinearGradientBrush(
                fillRect, Color.FromArgb(79, 125, 243), Color.FromArgb(124, 92, 252), 0f))
            {
                g.FillPath(br, fillPath);
            }
        }
    }
}
