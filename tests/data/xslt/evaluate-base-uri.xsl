<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate: the static base URI of the target expression (XSLT
     3.0 10.4.1) is the base-uri attribute, or that of the instruction. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:param name="dir" select="'http://example.com/dir/'"/>
<xsl:variable name="here" select="static-base-uri()"/>
<xsl:template match="/">
<out>
  <t n="default"><xsl:evaluate xpath="'static-base-uri() = $here, resolve-uri(''x'') = resolve-uri(''x'', $here)'"><xsl:with-param name="here" select="$here"/></xsl:evaluate></t>
  <t n="xml-base" xml:base="http://example.com/base/"><xsl:evaluate xpath="'static-base-uri(), resolve-uri(''x'')'"/></t>
  <t n="literal"><xsl:evaluate xpath="'static-base-uri(), resolve-uri(''x'')'" base-uri="http://example.com/a/b"/></t>
  <t n="avt"><xsl:evaluate xpath="'static-base-uri(), resolve-uri(''../x'')'" base-uri="{$dir}sub/"/></t>
  <t n="trimmed"><xsl:evaluate xpath="'static-base-uri()'" base-uri="  http://example.com/t  "/></t>
  <t n="xml-base-and-attribute" xml:base="http://example.com/base/"><xsl:evaluate xpath="'static-base-uri()'" base-uri="http://example.com/attr"/></t>
  <t n="relative"><xsl:evaluate xpath="'static-base-uri()'" base-uri="rel/x"/></t>
  <t n="relative-resolve"><xsl:try><xsl:evaluate xpath="'resolve-uri(''x'')'" base-uri="rel/x"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <!-- doc() and the like resolve against it -->
  <t n="doc-default"><xsl:evaluate xpath="'doc-available(''evaluate-base-uri.xml''), unparsed-text-available(''evaluate-base-uri.xml'')'"/></t>
  <t n="doc-elsewhere"><xsl:evaluate xpath="'doc-available(''evaluate-base-uri.xml''), unparsed-text-available(''evaluate-base-uri.xml'')'" base-uri="file:///nowhere/at/all/"/></t>
  <t n="doc-here"><xsl:evaluate xpath="'doc-available(''evaluate-base-uri.xml''), count(doc(''evaluate-base-uri.xml'')//e), unparsed-text-available(''evaluate-base-uri.xml''), count(unparsed-text-lines(''evaluate-base-uri.xml''))'" base-uri="{$here}"/></t>
  <t n="doc-sub"><xsl:evaluate xpath="'doc-available(''../evaluate-base-uri.xml'')'" base-uri="{resolve-uri('sub/x', $here)}"/></t>
  <!-- a function of the stylesheet keeps its own -->
  <t n="twice"><xsl:for-each select="'http://example.com/1', 'http://example.com/2', 'http://example.com/1'"><xsl:evaluate xpath="'static-base-uri()'" base-uri="{.}"/></xsl:for-each></t>
</out>
</xsl:template>
</xsl:stylesheet>
