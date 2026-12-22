<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="err">
<!-- last() in an xsl:merge-key: the focus is the one item, so it is 1
     (XSLT 3.0 15.5) and the three items are one group -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
<xsl:try>
  <xsl:merge>
    <xsl:merge-source select="1, 2, 3"><xsl:merge-key select="last()"/></xsl:merge-source>
    <xsl:merge-action><g k="{current-merge-key()}" n="{count(current-merge-group())}"/></xsl:merge-action>
  </xsl:merge>
  <xsl:catch><error code="{$err:code}"/></xsl:catch>
</xsl:try>
</out>
</xsl:template>
</xsl:stylesheet>
