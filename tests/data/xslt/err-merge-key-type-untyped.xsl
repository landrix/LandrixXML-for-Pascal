<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- a merge key of type xs:untypedAtomic against a number (XTTE2230) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source select="doc('_merge-a.xml')/log/e"><xsl:merge-key select="@k"/></xsl:merge-source>
  <xsl:merge-source select="2, 3"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action><g k="{current-merge-key()}"/></xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
