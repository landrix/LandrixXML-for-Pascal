<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- a merge key of an xsl:merge in an xsl:merge-action has no current merge
     group, not the outer one either (XTDE3480) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source select="1, 2"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action>
    <xsl:merge>
      <xsl:merge-source select="current-merge-group(), 7">
        <xsl:merge-key select=". + count(current-merge-group())"/>
      </xsl:merge-source>
      <xsl:merge-action><b><xsl:value-of select="current-merge-key()"/></b></xsl:merge-action>
    </xsl:merge>
  </xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
