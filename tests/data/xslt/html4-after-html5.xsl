<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- HTML 4, HTML5 and HTML 4 again in one run: the elements without an
     end tag are those of the version each time. Saxon difference:
     html4-after-html5, Saxon writes the second HTML 4 result with those of
     HTML5 -->
<xsl:output method="text"/>
<xsl:variable name="d"><p>a<br/>b<wbr/>c</p></xsl:variable>
<xsl:template match="/">
<xsl:for-each select="4.01, 5, 4.01"><xsl:value-of select="serialize($d, map{'method':'html', 'html-version':.})"/>|</xsl:for-each>
</xsl:template>
</xsl:stylesheet>
