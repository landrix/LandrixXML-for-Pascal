<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- current-merge-key() in a pattern (XTSE3500) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="a[current-merge-key() = 1]"/>
<xsl:template match="/">
<out>
<x/>
</out>
</xsl:template>
</xsl:stylesheet>
