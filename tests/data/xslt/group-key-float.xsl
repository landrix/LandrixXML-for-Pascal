<?xml version="1.0" encoding="UTF-8"?>
<!-- grouping keys compared as fn:distinct-values does: an xs:float and an
     xs:decimal as xs:float (0.1 and xs:float('0.1') are one key) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<xsl:output indent="yes" omit-xml-declaration="yes"/>
<xsl:template match="/">
<r>
<e n="num"><xsl:for-each-group select="0.1, xs:float('0.1'), 0.1e0, xs:double(xs:float('0.1')), 'x', xs:untypedAtomic('x'), xs:float('0.2'), 0.2" group-by="."><xsl:value-of select="current-grouping-key(), count(current-group()),''"/>|</xsl:for-each-group></e>
<e n="numdv"><xsl:value-of select="distinct-values((0.1, xs:float('0.1'), 0.1e0, xs:double(xs:float('0.1')), 'x', xs:untypedAtomic('x'), xs:float('0.2'), 0.2))" separator="|"/></e>
<e n="numadj"><xsl:for-each-group select="0.1, xs:float('0.1'), 0.1e0, xs:float('0.2'), 0.2, xs:float('0.2'),xs:double('NaN'),xs:float('NaN'),1,true(),'1'" group-adjacent="."><xsl:value-of select="current-grouping-key(), count(current-group()),''"/>|</xsl:for-each-group></e>
<e n="numcomp"><xsl:for-each-group select="0.1, xs:float('0.1'), 0.1e0" group-by=".,1" composite="yes"><xsl:value-of select="current-grouping-key(), count(current-group()),''"/>|</xsl:for-each-group></e>
<e n="types"><xsl:for-each-group select="xs:date('2020-01-01'),xs:dateTime('2020-01-01T00:00:00'),xs:date('2020-01-01Z'),xs:anyURI('x'),'x',xs:hexBinary('00'),xs:base64Binary('AA=='),xs:dayTimeDuration('PT0S'),xs:yearMonthDuration('P0M'),xs:gYear('2000'),xs:gYear('2000Z')" group-by="."><xsl:value-of select="current-grouping-key(), count(current-group()),''"/>|</xsl:for-each-group></e>
<e n="num3"><xsl:for-each-group select="xs:float('0.1'), 0.1, 0.1e0" group-by="."><xsl:value-of select="current-grouping-key(), count(current-group()),''"/>|</xsl:for-each-group></e>
<e n="num3dv"><xsl:value-of select="distinct-values((xs:float('0.1'), 0.1, 0.1e0)), distinct-values((0.1e0, 0.1,xs:float('0.1')))" separator="|"/></e>
<e n="exact"><xsl:for-each-group select="0.10000000149011612e0, 0.1, xs:float('0.1'), 0.1e0, 'a'" group-by="."><xsl:value-of select="current-grouping-key(), count(current-group()),''"/>|</xsl:for-each-group></e>
<e n="stamp"><xsl:for-each-group select="xs:dateTimeStamp('2026-01-01T00:00:00Z'), xs:dateTime('2026-01-01T01:00:00+01:00')" group-by="."><xsl:value-of select="current-grouping-key(), count(current-group()),''"/>|</xsl:for-each-group></e>
</r>
</xsl:template>
</xsl:stylesheet>
