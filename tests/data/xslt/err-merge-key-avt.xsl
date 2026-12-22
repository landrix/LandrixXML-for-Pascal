<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- xsl:merge-key: an order known only in the run that differs from the other merge source's (XTDE2210) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:param name="order" select="'descending'"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="." order="{$order}"/></xsl:merge-source>
  <xsl:merge-source select="'A', 'b'"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action><g k="{current-merge-key()}"/></xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
