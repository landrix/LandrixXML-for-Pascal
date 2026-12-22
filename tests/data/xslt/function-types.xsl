<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<!-- function types: the signatures of the XSLT functions and of
     stylesheet functions as function items (t: the declared type, u: a
     result type that is too narrow), function coercion by "as" on
     xsl:variable, xsl:param of a template and a function, and the result
     of a function -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:key name="k" match="*" use="."/>
<xsl:function name="f:typed" as="xs:string"><xsl:param name="a" as="xs:integer"/><xsl:param name="b"/><xsl:sequence select="string($a)"/></xsl:function>
<xsl:function name="f:untyped"><xsl:param name="a"/><xsl:sequence select="$a"/></xsl:function>
<xsl:function name="f:apply" as="xs:string*"><xsl:param name="g" as="function(xs:integer) as xs:string"/><xsl:param name="n" as="xs:integer"/>
  <xsl:sequence select="$g($n), string($g instance of function(xs:integer) as xs:string), string($g instance of function(item()*) as item()*)"/></xsl:function>
<xsl:function name="f:make" as="function(xs:integer) as xs:integer"><xsl:sequence select="function($x) { $x + 1 }"/></xsl:function>
<xsl:template name="call"><xsl:param name="g" as="function(xs:decimal) as item()*"/><xsl:value-of select="$g(2.5), $g instance of function(item()*) as item()*"/></xsl:template>
<xsl:template match="/">
<o>
<t n="current#0"><xsl:value-of select="current#0 instance of function() as item()"/></t>
<u n="current#0"><xsl:value-of select="current#0 instance of function() as item()"/></u>
<t n="format-dateTime#2"><xsl:value-of select="format-dateTime#2 instance of function(xs:dateTime?, xs:string) as xs:string?"/></t>
<u n="format-dateTime#2"><xsl:value-of select="format-dateTime#2 instance of function(xs:dateTime?, xs:string) as item()"/></u>
<t n="format-dateTime#5"><xsl:value-of select="format-dateTime#5 instance of function(xs:dateTime?, xs:string, xs:string?, xs:string?, xs:string?) as xs:string?"/></t>
<u n="format-dateTime#5"><xsl:value-of select="format-dateTime#5 instance of function(xs:dateTime?, xs:string, xs:string?, xs:string?, xs:string?) as item()"/></u>
<t n="format-date#2"><xsl:value-of select="format-date#2 instance of function(xs:date?, xs:string) as xs:string?"/></t>
<u n="format-date#2"><xsl:value-of select="format-date#2 instance of function(xs:date?, xs:string) as item()"/></u>
<t n="format-date#5"><xsl:value-of select="format-date#5 instance of function(xs:date?, xs:string, xs:string?, xs:string?, xs:string?) as xs:string?"/></t>
<u n="format-date#5"><xsl:value-of select="format-date#5 instance of function(xs:date?, xs:string, xs:string?, xs:string?, xs:string?) as item()"/></u>
<t n="format-time#2"><xsl:value-of select="format-time#2 instance of function(xs:time?, xs:string) as xs:string?"/></t>
<u n="format-time#2"><xsl:value-of select="format-time#2 instance of function(xs:time?, xs:string) as item()"/></u>
<t n="format-time#5"><xsl:value-of select="format-time#5 instance of function(xs:time?, xs:string, xs:string?, xs:string?, xs:string?) as xs:string?"/></t>
<u n="format-time#5"><xsl:value-of select="format-time#5 instance of function(xs:time?, xs:string, xs:string?, xs:string?, xs:string?) as item()"/></u>
<t n="generate-id#0"><xsl:value-of select="generate-id#0 instance of function() as xs:string"/></t>
<u n="generate-id#0"><xsl:value-of select="generate-id#0 instance of function() as item()"/></u>
<t n="generate-id#1"><xsl:value-of select="generate-id#1 instance of function(node()?) as xs:string"/></t>
<u n="generate-id#1"><xsl:value-of select="generate-id#1 instance of function(node()?) as item()"/></u>
<t n="key#2"><xsl:value-of select="key#2 instance of function(xs:string, xs:anyAtomicType*) as node()*"/></t>
<u n="key#2"><xsl:value-of select="key#2 instance of function(xs:string, xs:anyAtomicType*) as item()"/></u>
<t n="key#3"><xsl:value-of select="key#3 instance of function(xs:string, xs:anyAtomicType*, node()) as node()*"/></t>
<u n="key#3"><xsl:value-of select="key#3 instance of function(xs:string, xs:anyAtomicType*, node()) as item()"/></u>
<t n="format-number#2"><xsl:value-of select="format-number#2 instance of function(xs:numeric?, xs:string) as xs:string"/></t>
<u n="format-number#2"><xsl:value-of select="format-number#2 instance of function(xs:numeric?, xs:string) as item()"/></u>
<t n="format-number#3"><xsl:value-of select="format-number#3 instance of function(xs:numeric?, xs:string, xs:string?) as xs:string"/></t>
<u n="format-number#3"><xsl:value-of select="format-number#3 instance of function(xs:numeric?, xs:string, xs:string?) as item()"/></u>
<t n="system-property#1"><xsl:value-of select="system-property#1 instance of function(xs:string) as xs:string"/></t>
<u n="system-property#1"><xsl:value-of select="system-property#1 instance of function(xs:string) as item()"/></u>
<t n="function-available#1"><xsl:value-of select="function-available#1 instance of function(xs:string) as xs:boolean"/></t>
<u n="function-available#1"><xsl:value-of select="function-available#1 instance of function(xs:string) as item()"/></u>
<t n="function-available#2"><xsl:value-of select="function-available#2 instance of function(xs:string, xs:integer) as xs:boolean"/></t>
<u n="function-available#2"><xsl:value-of select="function-available#2 instance of function(xs:string, xs:integer) as item()"/></u>
<t n="element-available#1"><xsl:value-of select="element-available#1 instance of function(xs:string) as xs:boolean"/></t>
<u n="element-available#1"><xsl:value-of select="element-available#1 instance of function(xs:string) as item()"/></u>
<t n="regex-group#1"><xsl:value-of select="regex-group#1 instance of function(xs:integer) as xs:string"/></t>
<u n="regex-group#1"><xsl:value-of select="regex-group#1 instance of function(xs:integer) as item()"/></u>
<t n="doc#1"><xsl:value-of select="doc#1 instance of function(xs:string?) as document-node()?"/></t>
<u n="doc#1"><xsl:value-of select="doc#1 instance of function(xs:string?) as item()"/></u>
<t n="doc-available#1"><xsl:value-of select="doc-available#1 instance of function(xs:string?) as xs:boolean"/></t>
<u n="doc-available#1"><xsl:value-of select="doc-available#1 instance of function(xs:string?) as item()"/></u>
<t n="document#1"><xsl:value-of select="document#1 instance of function(item()*) as node()*"/></t>
<u n="document#1"><xsl:value-of select="document#1 instance of function(item()*) as item()"/></u>
<t n="document#2"><xsl:value-of select="document#2 instance of function(item()*, node()) as node()*"/></t>
<u n="document#2"><xsl:value-of select="document#2 instance of function(item()*, node()) as item()"/></u>
<t n="static-base-uri#0"><xsl:value-of select="static-base-uri#0 instance of function() as xs:anyURI?"/></t>
<u n="static-base-uri#0"><xsl:value-of select="static-base-uri#0 instance of function() as item()"/></u>
<t n="resolve-uri#1"><xsl:value-of select="resolve-uri#1 instance of function(xs:string?) as xs:anyURI?"/></t>
<u n="resolve-uri#1"><xsl:value-of select="resolve-uri#1 instance of function(xs:string?) as item()"/></u>
<t n="unparsed-text#1"><xsl:value-of select="unparsed-text#1 instance of function(xs:string?) as xs:string?"/></t>
<u n="unparsed-text#1"><xsl:value-of select="unparsed-text#1 instance of function(xs:string?) as item()"/></u>
<t n="unparsed-text#2"><xsl:value-of select="unparsed-text#2 instance of function(xs:string?, xs:string) as xs:string?"/></t>
<u n="unparsed-text#2"><xsl:value-of select="unparsed-text#2 instance of function(xs:string?, xs:string) as item()"/></u>
<t n="unparsed-text-available#1"><xsl:value-of select="unparsed-text-available#1 instance of function(xs:string?) as xs:boolean"/></t>
<u n="unparsed-text-available#1"><xsl:value-of select="unparsed-text-available#1 instance of function(xs:string?) as item()"/></u>
<t n="unparsed-text-available#2"><xsl:value-of select="unparsed-text-available#2 instance of function(xs:string?, xs:string) as xs:boolean"/></t>
<u n="unparsed-text-available#2"><xsl:value-of select="unparsed-text-available#2 instance of function(xs:string?, xs:string) as item()"/></u>
<t n="current-merge-group#0"><xsl:value-of select="current-merge-group#0 instance of function() as item()*"/></t>
<u n="current-merge-group#0"><xsl:value-of select="current-merge-group#0 instance of function() as item()"/></u>
<t n="current-merge-group#1"><xsl:value-of select="current-merge-group#1 instance of function(xs:string) as item()*"/></t>
<u n="current-merge-group#1"><xsl:value-of select="current-merge-group#1 instance of function(xs:string) as item()"/></u>
<t n="current-merge-key#0"><xsl:value-of select="current-merge-key#0 instance of function() as xs:anyAtomicType*"/></t>
<u n="current-merge-key#0"><xsl:value-of select="current-merge-key#0 instance of function() as xs:anyAtomicType"/></u>
<t n="accumulator-before#1"><xsl:value-of select="accumulator-before#1 instance of function(xs:string) as item()*"/></t>
<u n="accumulator-before#1"><xsl:value-of select="accumulator-before#1 instance of function(xs:string) as item()"/></u>
<t n="accumulator-after#1"><xsl:value-of select="accumulator-after#1 instance of function(xs:string) as item()*"/></t>
<u n="accumulator-after#1"><xsl:value-of select="accumulator-after#1 instance of function(xs:string) as item()"/></u>
<s n="f:typed#2"><xsl:value-of select="f:typed#2 instance of function(xs:integer, item()*) as xs:string, f:typed#2 instance of function(xs:decimal, item()*) as xs:string, f:typed#2 instance of function(xs:integer, item()*) as xs:integer"/></s>
<s n="f:untyped#1"><xsl:value-of select="f:untyped#1 instance of function(item()*) as item()*, f:untyped#1 instance of function(item()) as item()*, f:untyped#1 instance of function(item()*) as item()"/></s>
<xsl:variable name="v" as="function(xs:integer) as xs:string" select="function($x) { string($x * 2) }"/>
<c n="variable"><xsl:value-of select="$v(21), $v instance of function(xs:integer) as xs:string"/></c>
<xsl:variable name="w" as="function(xs:integer) as item()*" select="f:untyped#1"/>
<c n="coerced"><xsl:value-of select="$w(7), $w instance of function(item()*) as item()*, $w instance of function(xs:integer) as item()*, function-name($w), function-arity($w)"/></c>
<c n="apply"><xsl:value-of select="f:apply(function($a) { string($a) }, 3)"/></c>
<c n="apply-typed"><xsl:value-of select="f:apply(function($a as xs:integer) as xs:string { concat('n', $a) }, 4)"/></c>
<c n="result"><xsl:value-of select="f:make()(1), f:make() instance of function(xs:integer) as xs:integer"/></c>
<c n="template"><xsl:call-template name="call"><xsl:with-param name="g" select="function($x) { $x * 2 }"/></xsl:call-template></c>
</o>
</xsl:template>
</xsl:stylesheet>
