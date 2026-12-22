<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- xsl:merge-source with for-each-item and for-each-source (XTSE3195) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source for-each-source="'_merge-a.xml'" for-each-item="1" select="log/e">
    <xsl:merge-key select="xs:integer(@k)"/>
  </xsl:merge-source>
  <xsl:merge-action><g/></xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
