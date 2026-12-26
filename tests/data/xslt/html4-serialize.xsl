<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:output="http://www.w3.org/2010/xslt-xquery-serialization" exclude-result-prefixes="output">
<!-- fn:serialize with the html method and HTML 4 -->
<xsl:output method="text"/>
<xsl:variable name="d"><html><head><title>t</title></head><body><p>x<wbr/>&#160;</p></body></html></xsl:variable>
<xsl:variable name="p" as="element()*">
<output:serialization-parameters><output:method value="html"/><output:version value="4.0"/></output:serialization-parameters>
<output:serialization-parameters><output:method value="html"/><output:html-version value="4.0"/></output:serialization-parameters>
<output:serialization-parameters><output:method value="html"/><output:html-version value="4.01"/><output:version value="5.0"/></output:serialization-parameters>
</xsl:variable>
<xsl:template match="/">
<xsl:for-each select="$p"><xsl:value-of select="serialize($d, .)"/>|</xsl:for-each>
<xsl:value-of select="serialize($d, map{'method':'html', 'html-version':4.01, 'indent':true()})"/>
</xsl:template>
</xsl:stylesheet>
