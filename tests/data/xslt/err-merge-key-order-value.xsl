<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- an order of xsl:merge-key known only in the run that is no order (XTDE0030) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:param name="order" select="'up'"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source select="1, 2"><xsl:merge-key select="." order="{$order}"/></xsl:merge-source>
  <xsl:merge-action><g k="{current-merge-key()}"/></xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
