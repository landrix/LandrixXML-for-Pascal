<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- a template called in an xsl:merge-action has no current merge group (XTDE3480) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template name="t"><x><xsl:value-of select="count(current-merge-group())"/></x></xsl:template>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source select="1, 2"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action><xsl:call-template name="t"/></xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
