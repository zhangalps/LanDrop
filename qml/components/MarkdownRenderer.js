.pragma library

function escapeHtml(s) {
    return s.replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
}

var LATEX_SYMBOLS = {
    "\\leqslant": "⩽", "\\geqslant": "⩾", "\\leq": "≤", "\\le": "≤",
    "\\geq": "≥", "\\ge": "≥", "\\neq": "≠", "\\ne": "≠",
    "\\approx": "≈", "\\equiv": "≡", "\\sim": "∼",
    "\\times": "×", "\\div": "÷", "\\cdot": "·", "\\pm": "±", "\\mp": "∓",
    "\\infty": "∞", "\\partial": "∂", "\\nabla": "∇", "\\sum": "∑", "\\prod": "∏",
    "\\int": "∫", "\\forall": "∀", "\\exists": "∃", "\\in": "∈", "\\notin": "∉",
    "\\subset": "⊂", "\\subseteq": "⊆", "\\cup": "∪", "\\cap": "∩",
    "\\emptyset": "∅", "\\therefore": "∴", "\\because": "∵",
    "\\rightarrow": "→", "\\to": "→", "\\leftarrow": "←", "\\leftrightarrow": "↔",
    "\\Rightarrow": "⇒", "\\Leftarrow": "⇐", "\\Leftrightarrow": "⇔",
    "\\diamond": "◇", "\\star": "★", "\\circ": "∘", "\\bullet": "•",
    "\\alpha": "α", "\\beta": "β", "\\gamma": "γ", "\\delta": "δ",
    "\\epsilon": "ε", "\\theta": "θ", "\\lambda": "λ", "\\mu": "μ",
    "\\pi": "π", "\\rho": "ρ", "\\sigma": "σ", "\\phi": "φ", "\\omega": "ω",
    "\\Delta": "Δ", "\\Sigma": "Σ", "\\Omega": "Ω", "\\Pi": "Π",
    "\\qquad": "&nbsp;&nbsp;&nbsp;&nbsp;", "\\quad": "&nbsp;&nbsp;",
    "\\,": "&nbsp;", "\\;": "&nbsp;", "\\:": "&nbsp;", "\\ ": "&nbsp;", "\\%": "%"
}

function readBracedGroup(str, pos) {
    if (pos >= str.length || str.charAt(pos) !== "{") return null
    var depth = 0
    for (var i = pos; i < str.length; i++) {
        var ch = str.charAt(i)
        if (ch === "{") depth++
        else if (ch === "}") {
            depth--
            if (depth === 0) {
                return { content: str.slice(pos + 1, i), nextPos: i + 1 }
            }
        }
    }
    return null
}

function renderMathInline(tex) {
    var s = tex.trim()
    // Replace \begin{cases}...\end{cases}
    s = s.replace(/\\begin\{cases\}([\s\S]*?)\\end\{cases\}/g, function(_, body) {
        var rows = body.split(/\\\\/)
        var html = "<table style='display:inline-table; vertical-align:middle; border-collapse:collapse; margin:2px 4px;'><tr>"
        html += "<td rowspan='" + rows.length + "' style='font-size:24px; font-weight:300; padding-right:4px; vertical-align:middle; font-family:\"Cambria Math\", serif;'>{</td>"
        for (var r = 0; r < rows.length; r++) {
            var cols = rows[r].split("&")
            if (r > 0) html += "<tr>"
            for (var c = 0; c < cols.length; c++) {
                html += "<td style='padding:1px 6px; text-align:left;'>" + renderMathInline(cols[c]) + "</td>"
            }
            html += "</tr>"
        }
        html += "</table>"
        return html
    })

    // Replace \frac{a}{b}
    var fracIdx = s.indexOf("\\frac")
    while (fracIdx !== -1) {
        var p = fracIdx + 5
        while (p < s.length && s.charAt(p) === " ") p++
        var num = readBracedGroup(s, p)
        if (!num) break
        var p2 = num.nextPos
        while (p2 < s.length && s.charAt(p2) === " ") p2++
        var den = readBracedGroup(s, p2)
        if (!den) break
        var fracHtml = "<table style='display:inline-table; vertical-align:middle; border-collapse:collapse; margin:0 2px;'>"
            + "<tr><td style='border-bottom:1px solid currentColor; text-align:center; padding:0 3px; font-size:0.88em;'>" + renderMathInline(num.content) + "</td></tr>"
            + "<tr><td style='text-align:center; padding:0 3px; font-size:0.88em;'>" + renderMathInline(den.content) + "</td></tr></table>"
        s = s.slice(0, fracIdx) + fracHtml + s.slice(den.nextPos)
        fracIdx = s.indexOf("\\frac", fracIdx + fracHtml.length)
    }

    // Replace \sqrt{x}
    var sqrtIdx = s.indexOf("\\sqrt")
    while (sqrtIdx !== -1) {
        var sp = sqrtIdx + 5
        while (sp < s.length && s.charAt(sp) === " ") sp++
        var grp = readBracedGroup(s, sp)
        if (!grp) break
        var rep = "√(" + renderMathInline(grp.content) + ")"
        s = s.slice(0, sqrtIdx) + rep + s.slice(grp.nextPos)
        sqrtIdx = s.indexOf("\\sqrt", sqrtIdx + rep.length)
    }

    // Replace \text{...}, \mathrm{...}, \mathbf{...}
    s = s.replace(/\\(?:text|mathrm)\{([^{}]*)\}/g, "<span style='font-style:normal; font-family:sans-serif;'>$1</span>")
    s = s.replace(/\\mathbf\{([^{}]*)\}/g, "<b>$1</b>")

    // Replace superscripts ^{...} / ^x and subscripts _{...} / _x (avoid touching HTML tags)
    s = s.replace(/\^\{([^{}]*)\}/g, "<sup>$1</sup>")
    s = s.replace(/\^([A-Za-z0-9+\-])/g, "<sup>$1</sup>")
    s = s.replace(/_\{([^{}]*)\}/g, "<sub>$1</sub>")
    s = s.replace(/_([A-Za-z0-9+\-])/g, "<sub>$1</sub>")

    // Replace known LaTeX symbols (longest keys first via regex)
    s = s.replace(/\\[A-Za-z]+|\\[,;: %]/g, function(tok) {
        return LATEX_SYMBOLS.hasOwnProperty(tok) ? LATEX_SYMBOLS[tok] : tok
    })

    // Clean up remaining bare braces used for grouping like {0}
    s = s.replace(/\{([^{}<>]*)\}/g, "$1")
    return s
}

function renderInlineMarkdown(line, accentColor, codeBg) {
    var mathTokens = []
    var protectedLine = line.replace(/\$([^$\n]+?)\$/g, function(_, tex) {
        var idx = mathTokens.length
        mathTokens.push("<span style='font-family:\"Cambria Math\",\"Times New Roman\",serif; font-style:italic;'>"
                        + renderMathInline(tex) + "</span>")
        return "\x01MATH" + idx + "\x01"
    })

    var codeTokens = []
    protectedLine = protectedLine.replace(/`([^`]+?)`/g, function(_, code) {
        var idx = codeTokens.length
        codeTokens.push("<code style='background-color:" + codeBg + "; padding:1px 4px; font-family:Consolas,monospace;'>"
                        + escapeHtml(code) + "</code>")
        return "\x01CODE" + idx + "\x01"
    })

    var out = escapeHtml(protectedLine)
    out = out.replace(/\*\*([^*]+?)\*\*/g, "<b>$1</b>")
    out = out.replace(/\*([^*]+?)\*/g, "<i>$1</i>")
    out = out.replace(/\[([^\]]+)\]\(([^)]+)\)/g, "<a href='$2' style='color:" + accentColor + ";'>$1</a>")

    out = out.replace(/\x01CODE(\d+)\x01/g, function(_, i) { return codeTokens[parseInt(i, 10)] })
    out = out.replace(/\x01MATH(\d+)\x01/g, function(_, i) { return mathTokens[parseInt(i, 10)] })
    return out
}

function toRichHtml(markdown, textColor, mutedColor, codeBg, borderColor, accentColor) {
    if (!markdown || markdown.trim().length === 0) return ""

    // Extract display math $$...$$ into placeholders first
    var blockMath = []
    var src = markdown.replace(/\$\$\s*\n?([\s\S]*?)\n?\s*\$\$/g, function(_, tex) {
        var idx = blockMath.length
        blockMath.push("<div style='text-align:center; margin:10px 0; padding:8px 12px; background-color:"
                       + codeBg + "; font-family:\"Cambria Math\",\"Times New Roman\",serif; font-size:15px;'>"
                       + renderMathInline(tex) + "</div>")
        return "\n\x02BLOCKMATH" + idx + "\x02\n"
    })

    var lines = src.replace(/\r\n/g, "\n").split("\n")
    var html = "<div style='color:" + textColor + "; line-height:1.65; font-size:14px;'>"
    var inCode = false
    var inList = false

    for (var i = 0; i < lines.length; i++) {
        var line = lines[i]
        var trimmed = line.trim()

        if (trimmed.indexOf("```") === 0) {
            if (inList) { html += "</ul>"; inList = false }
            if (!inCode) {
                inCode = true
                html += "<pre style='background-color:" + codeBg + "; padding:10px; margin:8px 0; font-family:Consolas,monospace; font-size:12px; white-space:pre-wrap;'>"
            } else {
                inCode = false
                html += "</pre>"
            }
            continue
        }
        if (inCode) {
            html += escapeHtml(line) + "\n"
            continue
        }

        var bm = trimmed.match(/^\x02BLOCKMATH(\d+)\x02$/)
        if (bm) {
            if (inList) { html += "</ul>"; inList = false }
            html += blockMath[parseInt(bm[1], 10)]
            continue
        }

        if (trimmed.length === 0) {
            if (inList) { html += "</ul>"; inList = false }
            continue
        }

        // Markdown Table
        if (trimmed.charAt(0) === "|" && i + 1 < lines.length && /^\|?[\s:-]+\|/.test(lines[i + 1].trim())) {
            if (inList) { html += "</ul>"; inList = false }
            html += "<table border='1' cellspacing='0' cellpadding='5' style='border-collapse:collapse; border-color:" + borderColor + "; margin:8px 0; width:100%;'>"
            var headerCells = trimmed.replace(/^\||\|$/g, "").split("|")
            html += "<tr style='background-color:" + codeBg + "; font-weight:bold;'>"
            for (var hc = 0; hc < headerCells.length; hc++) {
                html += "<th>" + renderInlineMarkdown(headerCells[hc].trim(), accentColor, codeBg) + "</th>"
            }
            html += "</tr>"
            i += 2
            while (i < lines.length && lines[i].trim().charAt(0) === "|") {
                var rowCells = lines[i].trim().replace(/^\||\|$/g, "").split("|")
                html += "<tr>"
                for (var rc = 0; rc < rowCells.length; rc++) {
                    html += "<td>" + renderInlineMarkdown(rowCells[rc].trim(), accentColor, codeBg) + "</td>"
                }
                html += "</tr>"
                i++
            }
            i--
            html += "</table>"
            continue
        }

        // Headings
        var hMatch = trimmed.match(/^(#{1,6})\s+(.*)$/)
        if (hMatch) {
            if (inList) { html += "</ul>"; inList = false }
            var lvl = hMatch[1].length
            var sz = Math.max(14, 22 - lvl * 2)
            html += "<p style='font-size:" + sz + "px; font-weight:bold; margin:10px 0 4px 0;'>"
                    + renderInlineMarkdown(hMatch[2], accentColor, codeBg) + "</p>"
            continue
        }

        // Unordered list
        var ulMatch = trimmed.match(/^[-*+]\s+(.*)$/)
        if (ulMatch) {
            if (!inList) { html += "<ul style='margin:4px 0 8px 18px;'>"; inList = true }
            html += "<li>" + renderInlineMarkdown(ulMatch[1], accentColor, codeBg) + "</li>"
            continue
        }
        if (inList) { html += "</ul>"; inList = false }

        // Blockquote
        if (trimmed.indexOf("> ") === 0) {
            html += "<p style='border-left:3px solid " + accentColor + "; padding-left:10px; color:" + mutedColor + "; margin:6px 0;'>"
                    + renderInlineMarkdown(trimmed.slice(2), accentColor, codeBg) + "</p>"
            continue
        }

        // Normal paragraph
        html += "<p style='margin:4px 0 8px 0;'>" + renderInlineMarkdown(trimmed, accentColor, codeBg) + "</p>"
    }

    if (inList) html += "</ul>"
    if (inCode) html += "</pre>"
    html += "</div>"
    return html
}
