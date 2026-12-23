<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- a merge key of an xsl:merge in an xsl:merge-action sees the current
     merge group and key of the outer xsl:merge, as the select of its
     xsl:merge-source does (XSLT 3.0 15.6; Saxon difference
     merge-key-outer-group: Saxon raises XTDE3510; our result in
     merge-key-outer-group.ours); the inner xsl:merge-action sees its own -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source select="1, 2, 2"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action>
    <xsl:merge>
      <xsl:merge-source select="current-merge-group(), 7">
        <xsl:merge-key select=". + count(current-merge-group()) + 10 * current-merge-key()"/>
      </xsl:merge-source>
      <xsl:merge-action><b n="{count(current-merge-group())}"><xsl:value-of select="current-merge-key()"/></b></xsl:merge-action>
    </xsl:merge>
  </xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
