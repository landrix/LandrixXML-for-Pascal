<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- the merge sources of an xsl:merge have the same number of merge keys (XTSE2200) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source select="1"><xsl:merge-key select="."/><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-source select="1"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action><g/></xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
