<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate: tunnel="yes" on an xsl:with-param child is a static
     error (XSLT 3.0 9.10: the attribute must be omitted or no). -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
  <t n="tunnel"><xsl:try><xsl:evaluate xpath="'$a'"><xsl:with-param name="a" select="1" tunnel="yes"/></xsl:evaluate><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
</out>
</xsl:template>
</xsl:stylesheet>
