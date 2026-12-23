<!-- a static variable has the value it got at compile time, when there are
     no stylesheet functions; also inside a map, which is evaluated again -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<xsl:function name="f:m" visibility="public"><xsl:sequence select="1"/></xsl:function>
<xsl:variable name="s" static="yes" select="exists(function-lookup(QName('urn:f', 'm'), 0))"/>
<xsl:variable name="k" static="yes" select="map{'found': exists(function-lookup(QName('urn:f', 'm'), 0))}"/>
<xsl:variable name="t" static="yes" select="current-dateTime()" as="xs:dateTime"/>
<xsl:template match="/"><o s="{$s}" k="{$k?found}" t="{$t instance of xs:dateTime}" run="{exists(function-lookup(QName('urn:f', 'm'), 0))}"><xsl:if test="true()" use-when="$s">uw</xsl:if></o></xsl:template>
</xsl:stylesheet>
