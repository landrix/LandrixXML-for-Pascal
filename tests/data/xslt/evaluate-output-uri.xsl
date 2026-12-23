<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate: the target expression has no current output URI
     (XSLT 3.0 10.4.2: the XSLT-specific components of the dynamic
     context are absent), so current-output-uri#0, which it reaches
     through fn:function-lookup, gives the empty sequence. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:variable name="call" select="'count(function-lookup(QName(''http://www.w3.org/2005/xpath-functions'', ''current-output-uri''), 0)())'"/>
<xsl:template match="/">
<out>
  <t n="instruction">{count(current-output-uri())}</t>
  <t n="target"><xsl:evaluate xpath="$call"/></t>
  <t n="after">{count(current-output-uri())}</t>
</out>
</xsl:template>
</xsl:stylesheet>
